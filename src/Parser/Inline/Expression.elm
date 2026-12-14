module Parser.Inline.Expression exposing
    ( State
    , parse
    )

-- import L0.Parser.Expression

import AST.Language exposing (Expr(..), Expression)
import List.Extra
import Parser.Inline.Match as M
import Parser.Inline.Meta as Meta
import Parser.Inline.Symbol as Symbol exposing (Symbol(..))
import Parser.Inline.Token as Token exposing (Token(..))
import Tools.Loop exposing (Step(..), loop)
import XMarkdown.Config as Config



-- TYPES


type alias State =
    { step : Int
    , tokens : List Token
    , numberOfTokens : Int
    , tokenIndex : Int
    , committed : List Expression
    , stack : List Token
    , messages : List String
    , lineNumber : Int
    }



-- STATE FOR THE PARSER


initWithTokens : Int -> List Token -> State
initWithTokens lineNumber tokens =
    { step = 0
    , tokens = List.reverse tokens
    , numberOfTokens = List.length tokens
    , tokenIndex = 0
    , committed = []
    , stack = []
    , messages = []
    , lineNumber = lineNumber
    }



-- Exposed functions


parse : Int -> String -> List Expression
parse lineNumber str =
    str
        |> Token.run
        |> initWithTokens lineNumber
        |> run
        |> .committed


parseTokens : Int -> List Token -> List Expression
parseTokens lineNumber tokens =
    tokens
        |> initWithTokens lineNumber
        |> run
        |> .committed



-- PARSER


run : State -> State
run state =
    loop state nextStep
        |> (\state_ -> { state_ | committed = List.reverse state_.committed })


nextStep : State -> Step State State
nextStep state =
    case List.Extra.getAt state.tokenIndex state.tokens of
        Nothing ->
            if List.isEmpty state.stack then
                Done state

            else
                -- the stack is not empty, so we need to handle the parse error
                recoverFromError state

        Just token ->
            state
                |> advanceTokenIndex
                |> pushToken token
                |> reduceState
                |> (\st -> { st | step = st.step + 1 })
                |> Loop


advanceTokenIndex : State -> State
advanceTokenIndex state =
    { state | tokenIndex = state.tokenIndex + 1 }



-- PUSH


pushToken : Token -> State -> State
pushToken token state =
    case token of
        S str meta ->
            if String.right 1 str == " " then
                pushOrCommit token state

            else
                case List.Extra.getAt (meta.index + 1) state.tokens of
                    Just (Italic meta_) ->
                        state |> push token |> push (Italic meta_) |> advanceTokenIndex

                    Just (Bold meta_) ->
                        state |> push token |> push (Bold meta_) |> advanceTokenIndex

                    _ ->
                        -- TODO: this is the place!
                        pushOrCommit token state

        W _ _ ->
            pushOrCommit token state

        _ ->
            pushOnStack token state


pushOnStack : Token -> State -> State
pushOnStack token state =
    { state | stack = token :: state.stack }


pushOrCommit : Token -> State -> State
pushOrCommit token state =
    if List.isEmpty state.stack then
        commit token state

    else
        push token state


commit : Token -> State -> State
commit token state =
    case exprOfToken token of
        Nothing ->
            state

        Just expr ->
            -- TODO: the "0" below is problematics, but I am using this rather than token.index
            -- TODO: in order to match what the TOC needs
            { state | committed = AST.Language.updateMeta (\m -> { m | id = makeId state.lineNumber 0 }) expr :: state.committed }


exprOfToken : Token -> Maybe Expression
exprOfToken token =
    case token of
        S str loc ->
            Just (Text str loc)

        W str loc ->
            Just (Text str loc)

        _ ->
            Nothing


push : Token -> State -> State
push token state =
    { state | stack = token :: state.stack }


{-| Build a meta whose begin/end span all tokens currently on the stack.
The tokens already carry within-line column offsets (set in Parser.Inline.Token),
so this recovers the true source span of a reduced construct (bold, italic,
link, image, math, …) instead of discarding it as { begin = 0, end = 0 }.
-}
stackSpan : State -> Meta.Meta
stackSpan state =
    let
        metas =
            List.map Token.getMeta state.stack
    in
    { begin = metas |> List.map .begin |> List.minimum |> Maybe.withDefault 0
    , end = metas |> List.map .end |> List.maximum |> Maybe.withDefault 0
    , index = state.tokenIndex
    , id = makeId state.lineNumber state.tokenIndex
    }



-- REDUCE


reduceState : State -> State
reduceState state =
    let
        -- peek : Maybe Token
        reducible1 =
            isReducible state.stack || closesBracketedText state
    in
    -- if state.tokenIndex >= state.numberOfTokens || (reducible1 && not (isLBToken peek)) then
    if state.tokenIndex >= state.numberOfTokens || reducible1 then
        let
            symbols =
                state.stack |> Symbol.convertTokens |> List.reverse
        in
        case List.head symbols of
            Just M ->
                handleMathSymbol symbols state

            Just ML ->
                handleMathTokenLeftSymbol symbols state

            Just C ->
                handleCodeSymbol symbols state

            Just SBold ->
                case symbols of
                    SBold :: SItalic :: _ ->
                        case List.reverse symbols of
                            SBold :: SItalic :: _ ->
                                handleBoldItalic state

                            _ ->
                                state

                    _ ->
                        handleBoldSymbol symbols state

            Just SItalic ->
                handleItalicSymbol symbols state

            Just LBracket ->
                if symbols == [ LBracket, RBracket, LParen, RParen ] then
                    handleLink state

                else
                    handleBracketedText state

            Just SImage ->
                handleImage state

            Just LParen ->
                handleParens state

            _ ->
                state

    else
        state


takeMiddleReversed : List a -> List a
takeMiddleReversed list =
    list
        |> List.drop 1
        |> List.reverse
        |> List.drop 1


takeMiddle : List a -> List a
takeMiddle list =
    list
        |> List.take (List.length list - 1)
        |> List.drop 1


handleLink : State -> State
handleLink state =
    let
        expr =
            case state.stack of
                [ RP _, S url _, LP _, RB _, S linkText _, LB _ ] ->
                    Fun "link" [ Text (linkText ++ " " ++ url) meta ] meta

                [ RP _, LP _, RB _, S linkText _, LB _ ] ->
                    Fun "red" [ Text ("[" ++ linkText ++ "](no label)") meta ] meta

                [ RP _, S url _, LP _, RB _, LB _ ] ->
                    Fun "red" [ Text ("[Link: no label](" ++ url ++ ")") meta ] meta

                _ ->
                    Fun "red" [ Text "[Link: no label or url]" meta ] meta

        meta =
            stackSpan state
    in
    { state | committed = expr :: state.committed, stack = [] }


{-| The stack holds bracketed text such as `[note \(x\)]` that is not the
label of a link: its brackets balance and the next token is not the `(` that
would start a url.
-}
closesBracketedText : State -> Bool
closesBracketedText state =
    let
        nextIsLParen =
            case List.Extra.getAt state.tokenIndex state.tokens of
                Just (LP _) ->
                    True

                _ ->
                    False
    in
    not nextIsLParen
        && M.closesGroup LBracket RBracket (state.stack |> List.reverse |> Symbol.convertTokens)


handleBracketedText : State -> State
handleBracketedText =
    handleGroup "[" "]" LBracket RBracket


handleParens : State -> State
handleParens =
    handleGroup "(" ")" LParen RParen


{-| Commit a bracketed or parenthesized group from the stack. Plain text
stays a single Text, as in `(a b)`. Otherwise the opening delimiter, the
parsed inside, and the closing delimiter (if the group is closed) are
committed, so math, emphasis, code and links inside the group are kept.
-}
handleGroup : String -> String -> Symbol -> Symbol -> State -> State
handleGroup open close openSymbol closeSymbol state =
    let
        tokens =
            List.reverse state.stack

        meta =
            stackSpan state

        isText token =
            case token of
                S _ _ ->
                    True

                W _ _ ->
                    True

                _ ->
                    False

        closed =
            M.closesGroup openSymbol closeSymbol (Symbol.convertTokens tokens)

        inner =
            if closed then
                tokens |> List.drop 1 |> List.reverse |> List.drop 1 |> List.reverse

            else
                List.drop 1 tokens
    in
    if List.all isText inner then
        { state | committed = Text (Token.toString tokens) meta :: state.committed, stack = [] }

    else
        let
            exprs =
                Text open meta
                    :: (inner |> List.indexedMap Token.setIndex |> List.reverse |> parseTokens state.lineNumber)
                    ++ (if closed then
                            [ Text close meta ]

                        else
                            []
                       )
        in
        { state | committed = List.reverse exprs ++ state.committed, stack = [] }


handleImage : State -> State
handleImage state =
    let
        data =
            case state.stack of
                [ RP _, S url _, LP _, RB _, S label _, LB _, Image _ ] ->
                    { label = label, url = url }

                _ ->
                    { label = "no image label", url = "no image url" }

        expr =
            Fun "image" [ Text (data.url ++ " " ++ data.label) meta ] meta

        meta =
            stackSpan state
    in
    { state | committed = expr :: state.committed, stack = [] }


handleItalicSymbol : List Symbol -> State -> State
handleItalicSymbol symbols state =
    if List.length symbols > 1 && List.head symbols == Just SItalic && List.Extra.last symbols == Just SItalic then
        let
            meta =
                stackSpan state

            innerExprs : List Expression
            innerExprs =
                takeMiddle state.stack |> parseTokens 0

            expr =
                Fun "italic" innerExprs meta
        in
        { state | stack = [], committed = expr :: state.committed }

    else
        state


handleBoldSymbol : List Symbol -> State -> State
handleBoldSymbol symbols state =
    if List.length symbols > 1 && List.head symbols == Just SBold && List.Extra.last symbols == Just SBold then
        let
            meta =
                stackSpan state

            innerExprs : List Expression
            innerExprs =
                takeMiddle state.stack |> parseTokens 0

            expr =
                Fun "bold" innerExprs meta
        in
        { state | stack = [], committed = expr :: state.committed }

    else
        state


handleBoldItalic : State -> State
handleBoldItalic state =
    let
        n =
            List.length state.stack

        inner =
            state.stack |> List.take (n - 2) |> List.drop 2

        exprs =
            parseTokens 0 inner

        meta =
            stackSpan state

        expr =
            Fun "bold" [ Fun "italic" exprs meta ] meta
    in
    { state | stack = [], committed = expr :: state.committed }


handleMathSymbol : List Symbol -> State -> State
handleMathSymbol symbols state =
    if symbols == [ M, M ] then
        let
            content =
                takeMiddleReversed state.stack |> Token.toString2

            expr =
                VFun "math" content (stackSpan state)
        in
        { state | stack = [], committed = expr :: state.committed }

    else
        state


handleMathTokenLeftSymbol : List Symbol -> State -> State
handleMathTokenLeftSymbol symbols state =
    if symbols == [ ML, MR ] then
        let
            content =
                takeMiddleReversed state.stack |> Token.toString2

            expr =
                VFun "math" content (stackSpan state)
        in
        { state | stack = [], committed = expr :: state.committed }

    else
        state


handleCodeSymbol : List Symbol -> State -> State
handleCodeSymbol symbols state =
    if symbols == [ C, C ] then
        let
            content =
                takeMiddleReversed state.stack |> Token.toString2

            expr =
                VFun "code" content (stackSpan state)
        in
        { state | stack = [], committed = expr :: state.committed }

    else
        state


errorMessage : String -> Expression
errorMessage message =
    Fun "red" [ Text message dummyLocWithId ] dummyLocWithId


errorMessageBold : String -> Expression
errorMessageBold message =
    Fun "bold" [ Fun "red" [ Text message dummyLocWithId ] dummyLocWithId ] dummyLocWithId


isReducible : List Token -> Bool
isReducible tokens =
    let
        preliminary =
            tokens |> List.reverse |> Symbol.convertTokens |> List.filter (\_ -> True)
    in
    if preliminary == [] then
        False

    else
        preliminary |> M.reducible



-- TODO: finish recoverFromError


recoverFromError : State -> Step State State
recoverFromError state =
    case List.reverse state.stack of
        (S content meta) :: (Italic _) :: _ ->
            Loop
                { state
                    | tokens =
                        state.tokens
                            |> Token.changeTokenContentAt meta.index (String.trim content)
                            |> insertAt meta.index (Italic meta)
                            |> Token.changeTokenIndicesFrom (meta.index + 1) 1
                    , tokenIndex = meta.index
                    , stack = []
                    , committed = Fun "pink" [ Text " *" dummyLocWithId ] dummyLocWithId :: state.committed
                }

        (S content meta) :: (Bold _) :: _ ->
            Loop
                { state
                    | tokens =
                        state.tokens
                            |> Token.changeTokenContentAt meta.index (String.trim content)
                            |> insertAt meta.index (Bold meta)
                            |> Token.changeTokenIndicesFrom (meta.index + 1) 1
                    , tokenIndex = meta.index
                    , stack = []
                    , committed = Fun "pink" [ Text " **" dummyLocWithId ] dummyLocWithId :: state.committed
                }

        (LB _) :: (S txt meta) :: (RB _) :: [] ->
            Loop { state | stack = [], committed = Text ("[" ++ txt ++ "]") meta :: [] }

        (Italic meta) :: [] ->
            if List.isEmpty state.committed then
                Loop { state | stack = [], committed = errorMessage "*" :: [] }

            else
                let
                    expr =
                        case List.head state.committed of
                            Just (Text str1 meta1) ->
                                Fun "italic" [ Text str1 meta1 ] meta1

                            _ ->
                                Fun "italic" [ Text "??" meta ] meta
                in
                Loop
                    { state
                        | stack = []
                        , committed = expr :: errorMessage "*?1" :: List.drop 1 state.committed
                        , tokenIndex = meta.index + 1
                        , messages = [ "!!" ]
                    }

        (Italic _) :: (S str meta2) :: [] ->
            Loop
                { state
                    | stack = []
                    , committed =
                        errorMessage "* "
                            :: Fun "italic" [ Text str dummyLocWithId ] dummyLocWithId
                            :: state.committed
                    , tokenIndex = meta2.index + 1
                }

        (Italic _) :: (S str _) :: (Bold meta3) :: [] ->
            Loop
                { state
                    | stack = []
                    , committed =
                        Fun "pink" [ Text "* << extra? " dummyLocWithId ] dummyLocWithId
                            :: Fun "italic" [ Text str dummyLocWithId ] dummyLocWithId
                            :: state.committed
                    , tokenIndex = meta3.index + 1
                }

        (Italic _) :: (S str _) :: (Bold meta3) :: _ ->
            if String.right 1 str == " " then
                Loop
                    { state
                        | stack = []
                        , committed =
                            Fun "pink" [ Text "* " dummyLocWithId ] dummyLocWithId
                                :: Fun "italic" [ Text str dummyLocWithId ] dummyLocWithId
                                :: state.committed
                        , tokenIndex = meta3.index
                    }

            else
                Loop
                    { state
                        | stack = []
                        , committed =
                            Fun "pink" [ Text "* << extra? " dummyLocWithId ] dummyLocWithId
                                :: Fun "italic" [ Text str dummyLocWithId ] dummyLocWithId
                                :: state.committed
                        , tokenIndex = meta3.index + 1
                    }

        (Italic _) :: (S str meta2) :: _ ->
            Loop
                { state
                    | stack = []
                    , committed =
                        errorMessage "* "
                            :: Fun "italic" [ Text str dummyLocWithId ] dummyLocWithId
                            :: state.committed
                    , tokenIndex = meta2.index + 1
                }

        (Italic meta1) :: rest ->
            case List.Extra.last rest of
                Just (Bold meta2) ->
                    Loop
                        { state
                            | stack = []
                            , tokens =
                                List.Extra.setAt meta2.index (Italic meta2) state.tokens
                                    |> insertAt meta2.index (S "* << extra? " { meta2 | index = meta2.index + 1 })
                                    |> Token.changeTokenIndicesFrom (meta2.index + 2) 1
                            , tokenIndex = meta2.index + 2
                        }

                Just _ ->
                    Loop
                        { state
                            | stack = []
                            , committed = state.committed ++ (errorMessage "*??1a" :: List.drop 1 state.committed)
                            , tokenIndex = meta1.index + 1
                            , messages = [ "!!" ]
                        }

                Nothing ->
                    Loop
                        { state
                            | stack = []
                            , committed = state.committed ++ (errorMessage "*??1b" :: List.drop 1 state.committed)
                            , tokenIndex = meta1.index + 1
                            , messages = [ "!!" ]
                        }

        (Bold meta) :: [] ->
            if List.isEmpty state.committed then
                Loop { state | stack = [], committed = errorMessage "**" :: [] }

            else
                let
                    expr =
                        case List.head state.committed of
                            Just (Text str1 meta1) ->
                                Fun "bold" [ Text str1 meta1 ] meta1

                            _ ->
                                Fun "bold" [ Text "??" meta ] meta
                in
                Loop
                    { state
                        | stack = []
                        , committed = expr :: errorMessage "**?2" :: List.drop 1 state.committed
                        , tokenIndex = meta.index + 1
                        , messages = [ "!!" ]
                    }

        (Bold _) :: (S str meta) :: [] ->
            Loop
                { state
                    | stack = []
                    , committed = errorMessage "** " :: Fun "bold" [ Text str meta ] meta :: state.committed
                    , tokenIndex = meta.index + 1
                    , messages = [ "!!" ]
                }

        (Bold _) :: (S str _) :: (Italic meta3) :: _ ->
            Loop
                { state
                    | stack = []
                    , committed =
                        errorMessage "* "
                            :: Fun "bold" [ Text str dummyLocWithId ] dummyLocWithId
                            :: state.committed
                    , tokenIndex = meta3.index + 1
                    , messages = [ "!!" ]
                }

        -- dollar sign with no closing dollar sign
        (MathToken meta) :: rest ->
            let
                content =
                    Token.toString2 rest

                message =
                    if content == "" then
                        "$?$"

                    else
                        "$ "
            in
            Loop
                { state
                    | committed = errorMessage message :: state.committed
                    , stack = []
                    , tokenIndex = meta.index + 1
                    , numberOfTokens = 0
                    , messages = prependMessage state.lineNumber "opening dollar sign needs to be matched with a closing one" state.messages
                }

        -- \( with no closing \)
        (MathTokenLeft meta) :: rest ->
            let
                content =
                    Token.toString2 rest

                message =
                    if content == "" then
                        "\\(?\\)"

                    else
                        "\\( "
            in
            Loop
                { state
                    | committed = errorMessage message :: state.committed
                    , stack = []
                    , tokenIndex = meta.index + 1
                    , numberOfTokens = 0
                    , messages = prependMessage state.lineNumber "opening \\( needs to be matched with a closing \\)" state.messages
                }

        -- backtick with no closing backtick
        (CodeToken meta) :: rest ->
            let
                content =
                    Token.toString2 rest

                message =
                    if content == "" then
                        "`?`"

                    else
                        "` "
            in
            Loop
                { state
                    | committed = errorMessageBold message :: state.committed
                    , stack = []
                    , tokenIndex = meta.index + 1
                    , numberOfTokens = 0
                    , messages = prependMessage state.lineNumber "opening backtick needs to be matched with a closing one" state.messages
                }

        _ ->
            Done { state | committed = Fun "red" [ Text (Token.toString (List.reverse state.stack)) Meta.dummy ] Meta.dummy :: state.committed, stack = [] }


makeId : Int -> Int -> String
makeId lineNumber tokenIndex =
    Config.expressionIdPrefix ++ String.fromInt lineNumber ++ "." ++ String.fromInt tokenIndex



-- HELPERS


insertAt : Int -> a -> List a -> List a
insertAt k a list =
    let
        ( p, q ) =
            List.Extra.splitAt k list
    in
    p ++ (a :: q)


dummyTokenIndex =
    0


dummyLocWithId =
    { begin = 0, end = 0, index = dummyTokenIndex, id = "dummy (3)" }


prependMessage : Int -> String -> List String -> List String
prependMessage lineNumber message messages =
    (message ++ " (line " ++ String.fromInt lineNumber ++ ")") :: List.take 2 messages
