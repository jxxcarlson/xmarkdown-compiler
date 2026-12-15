module Highlight.Code exposing
    ( Kind(..), Token, highlight
    , color, isItalic, className, kinds
    , panelBackground, panelBorder, labelColor
    )

{-| Syntax highlighting of fenced code blocks, shared by the view
(`Render.VerbatimBlock`), HTML export (`HTML.Block`) and LaTeX export
(`LaTeX.Block`).

A code block is turned into lines of classified tokens. Lean is scanned
by `Highlight.Lean`; Elm, JavaScript, Python, Go, CSS, SQL, JSON, XML,
Kotlin and Nix by pablohirafuji/elm-syntax-highlight, whose styles are
mapped onto the same kinds. Each output then colors the tokens from the
palettes below (One Light / One Dark).

@docs Kind, Token, highlight
@docs color, isItalic, className, kinds
@docs panelBackground, panelBorder, labelColor

-}

import Highlight.Lean
import Parser
import SyntaxHighlight
import XMarkdown.Types exposing (Theme(..))


type Kind
    = Plain
    | Comment
    | Keyword
    | Definition
    | Parameter
    | Type
    | Function
    | Str
    | Number


type alias Token =
    ( Kind, String )


kinds : List Kind
kinds =
    [ Plain, Comment, Keyword, Definition, Parameter, Type, Function, Str, Number ]


{-| The lines of `code` as tokens, if `language` is one we highlight.
Concatenating the tokens of each line gives back that line.
-}
highlight : Maybe String -> String -> Maybe (List (List Token))
highlight language code =
    case Maybe.map (String.toLower >> String.trim) language of
        Just "lean" ->
            Just (Highlight.Lean.tokens code |> List.map (Tuple.mapFirst fromLean) |> splitLines)

        Just "lean4" ->
            highlight (Just "lean") code

        Just lang ->
            libraryParser lang
                |> Maybe.andThen (\parse -> parse code |> Result.toMaybe)
                |> Maybe.map
                    (SyntaxHighlight.toCustom libraryTransform
                        -- the library ends each line but the last with "\n"
                        >> List.map
                            (List.map (Tuple.mapSecond (String.replace "\n" ""))
                                >> List.filter (\( _, text ) -> text /= "")
                            )
                    )

        Nothing ->
            Nothing


fromLean : Highlight.Lean.Kind -> Kind
fromLean kind =
    case kind of
        Highlight.Lean.Plain ->
            Plain

        Highlight.Lean.Comment ->
            Comment

        Highlight.Lean.Keyword ->
            Keyword

        Highlight.Lean.Definition ->
            Definition

        Highlight.Lean.Parameter ->
            Parameter

        Highlight.Lean.Str ->
            Str

        Highlight.Lean.Number ->
            Number


libraryParser : String -> Maybe (String -> Result (List Parser.DeadEnd) SyntaxHighlight.HCode)
libraryParser lang =
    case lang of
        "elm" ->
            Just SyntaxHighlight.elm

        "javascript" ->
            Just SyntaxHighlight.javascript

        "js" ->
            Just SyntaxHighlight.javascript

        "python" ->
            Just SyntaxHighlight.python

        "py" ->
            Just SyntaxHighlight.python

        "go" ->
            Just SyntaxHighlight.go

        "css" ->
            Just SyntaxHighlight.css

        "sql" ->
            Just SyntaxHighlight.sql

        "json" ->
            Just SyntaxHighlight.json

        "xml" ->
            Just SyntaxHighlight.xml

        "html" ->
            Just SyntaxHighlight.xml

        "kotlin" ->
            Just SyntaxHighlight.kotlin

        "kt" ->
            Just SyntaxHighlight.kotlin

        "nix" ->
            Just SyntaxHighlight.nix

        _ ->
            Nothing


{-| elm-syntax-highlight's styles: style1 number, style2 string, style3
keyword and operators, style4 second keywords (Python's `def`), group
symbols and type signatures, style5 function, style6 literal keyword and
capitalized type, style7 argument. As in the library's One Dark theme,
style4 is colored like a keyword.
-}
libraryTransform : SyntaxHighlight.CustomTransform Token (List Token)
libraryTransform =
    { noOperation = identity
    , highlight = identity
    , addition = identity
    , deletion = identity
    , default = Tuple.pair Plain
    , comment = Tuple.pair Comment
    , style1 = Tuple.pair Number
    , style2 = Tuple.pair Str
    , style3 = Tuple.pair Keyword
    , style4 = Tuple.pair Keyword
    , style5 = Tuple.pair Function
    , style6 = Tuple.pair Type
    , style7 = Tuple.pair Parameter
    }


{-| Split tokens at newlines into lines; empty pieces are dropped.
-}
splitLines : List Token -> List (List Token)
splitLines tokens =
    let
        step ( kind, text ) ( current, done ) =
            case String.split "\n" text of
                first :: rest ->
                    List.foldl
                        (\piece ( cur, dn ) -> ( addPiece kind piece [], List.reverse cur :: dn ))
                        ( addPiece kind first current, done )
                        rest

                [] ->
                    ( current, done )

        addPiece kind piece acc =
            if piece == "" then
                acc

            else
                ( kind, piece ) :: acc

        ( last, finished ) =
            List.foldl step ( [], [] ) tokens
    in
    List.reverse (List.reverse last :: finished)



-- PALETTES


{-| The color of a kind of token, as a CSS hex color.
-}
color : Theme -> Kind -> String
color theme kind =
    case theme of
        Light ->
            case kind of
                Plain ->
                    "#383a42"

                Comment ->
                    "#a0a1a7"

                Keyword ->
                    "#a626a4"

                Definition ->
                    "#c45f00"

                Parameter ->
                    "#c45f00"

                Type ->
                    "#c18401"

                Function ->
                    "#4078f2"

                Str ->
                    "#50a14f"

                Number ->
                    "#986801"

        Dark ->
            case kind of
                Plain ->
                    "#dcdfe4"

                Comment ->
                    "#8b919c"

                Keyword ->
                    "#c678dd"

                Definition ->
                    "#e5a15d"

                Parameter ->
                    "#e5a15d"

                Type ->
                    "#e5c07b"

                Function ->
                    "#61afef"

                Str ->
                    "#98c379"

                Number ->
                    "#d19a66"


isItalic : Kind -> Bool
isItalic kind =
    kind == Comment


{-| CSS class (HTML export) and color name (LaTeX export) suffix.
-}
className : Kind -> String
className kind =
    case kind of
        Plain ->
            "plain"

        Comment ->
            "comment"

        Keyword ->
            "keyword"

        Definition ->
            "definition"

        Parameter ->
            "parameter"

        Type ->
            "type"

        Function ->
            "function"

        Str ->
            "string"

        Number ->
            "number"


panelBackground : Theme -> String
panelBackground theme =
    case theme of
        Light ->
            "#f6f8fa"

        Dark ->
            "#2b2d31"


panelBorder : Theme -> String
panelBorder theme =
    case theme of
        Light ->
            "#e1e4e8"

        Dark ->
            "#3a3d42"


labelColor : Theme -> String
labelColor theme =
    case theme of
        Light ->
            "#57606a"

        Dark ->
            "#c9ccd1"
