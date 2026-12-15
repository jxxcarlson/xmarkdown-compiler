module Highlight.Lean exposing (Kind(..), tokens)

{-| A lexical scanner for Lean 4, for syntax highlighting.

It recognizes `--` and nested `/- ... -/` comments, strings, numbers,
keywords (including the sorts `Type`, `Prop`, `Sort`, `#check`-style
commands and `λ`), the name declared after `theorem`, `def`, … and the
names bound in a binder such as `{x y : α}`, `(h : P)` or `[inst : C]`
(names before a `:` that is not `:=`). Everything else is plain text.

Concatenating the tokens gives back the source exactly.

-}


type Kind
    = Plain
    | Comment
    | Keyword
    | Definition
    | Parameter
    | Str
    | Number


tokens : String -> List ( Kind, String )
tokens source =
    scan NoName (String.toList source) []
        |> List.reverse
        |> mergePlain


{-| Whether the next identifier is the name of a declaration.
-}
type Expect
    = DeclName
    | NoName


scan : Expect -> List Char -> List ( Kind, String ) -> List ( Kind, String )
scan expect chars acc =
    case chars of
        [] ->
            acc

        '-' :: '-' :: rest ->
            let
                ( body, rest2 ) =
                    spanChars (\c -> c /= '\n') rest
            in
            scan NoName rest2 (( Comment, "--" ++ body ) :: acc)

        '/' :: '-' :: rest ->
            let
                ( body, rest2 ) =
                    blockComment 1 rest []
            in
            scan NoName rest2 (( Comment, "/-" ++ body ) :: acc)

        '"' :: rest ->
            let
                ( body, rest2 ) =
                    stringBody rest []
            in
            scan NoName rest2 (( Str, "\"" ++ body ) :: acc)

        c :: rest ->
            if isSpace c then
                let
                    ( spaces, rest2 ) =
                        spanChars isSpace chars
                in
                scan expect rest2 (( Plain, spaces ) :: acc)

            else if c == 'λ' then
                scan NoName rest (( Keyword, "λ" ) :: acc)

            else if c == '#' && startsIdentifier rest then
                let
                    ( name, rest2 ) =
                        identifier rest
                in
                scan NoName rest2 (( Keyword, "#" ++ name ) :: acc)

            else if Char.isDigit c then
                let
                    ( digits, rest2 ) =
                        number chars []
                in
                scan NoName rest2 (( Number, digits ) :: acc)

            else if isIdStart c then
                let
                    ( name, rest2 ) =
                        identifier chars
                in
                if List.member name keywords then
                    scan
                        (if List.member name declarationKeywords then
                            DeclName

                         else
                            NoName
                        )
                        rest2
                        (( Keyword, name ) :: acc)

                else
                    case expect of
                        DeclName ->
                            scan NoName rest2 (( Definition, name ) :: acc)

                        NoName ->
                            scan NoName rest2 (( Plain, name ) :: acc)

            else if List.member c [ '(', '{', '[', '⦃' ] then
                let
                    acc1 =
                        ( Plain, String.fromChar c ) :: acc
                in
                case binder rest of
                    Just ( names, rest2 ) ->
                        scan NoName rest2 (List.foldl (::) acc1 names)

                    Nothing ->
                        scan NoName rest acc1

            else
                scan NoName rest (( Plain, String.fromChar c ) :: acc)


{-| The names of a binder, after its opening bracket: identifiers
separated by spaces, then `:` (not `:=`). Returns the tokens for the
names and the spaces between them, and the text from the `:` on.
-}
binder : List Char -> Maybe ( List ( Kind, String ), List Char )
binder chars =
    let
        go cs acc count =
            let
                ( spaces, rest ) =
                    spanChars isSpace cs

                acc1 =
                    if spaces == "" then
                        acc

                    else
                        ( Plain, spaces ) :: acc
            in
            case rest of
                ':' :: '=' :: _ ->
                    Nothing

                ':' :: _ ->
                    if count > 0 then
                        Just ( List.reverse acc1, rest )

                    else
                        Nothing

                c :: _ ->
                    if isIdStart c then
                        let
                            ( name, rest2 ) =
                                identifier rest
                        in
                        if List.member name keywords then
                            Nothing

                        else
                            go rest2 (( Parameter, name ) :: acc1) (count + 1)

                    else
                        Nothing

                [] ->
                    Nothing
    in
    go chars [] 0


{-| The rest of a block comment after its `/-`, through the matching `-/`
(comments nest).
-}
blockComment : Int -> List Char -> List Char -> ( String, List Char )
blockComment depth chars acc =
    case chars of
        '-' :: '/' :: rest ->
            if depth == 1 then
                ( String.fromList (List.reverse ('/' :: '-' :: acc)), rest )

            else
                blockComment (depth - 1) rest ('/' :: '-' :: acc)

        '/' :: '-' :: rest ->
            blockComment (depth + 1) rest ('-' :: '/' :: acc)

        c :: rest ->
            blockComment depth rest (c :: acc)

        [] ->
            ( String.fromList (List.reverse acc), [] )


{-| The rest of a string after its opening quote, through the closing one.
-}
stringBody : List Char -> List Char -> ( String, List Char )
stringBody chars acc =
    case chars of
        '\\' :: c :: rest ->
            stringBody rest (c :: '\\' :: acc)

        '"' :: rest ->
            ( String.fromList (List.reverse ('"' :: acc)), rest )

        c :: rest ->
            stringBody rest (c :: acc)

        [] ->
            ( String.fromList (List.reverse acc), [] )


number : List Char -> List Char -> ( String, List Char )
number chars acc =
    case chars of
        '.' :: d :: rest ->
            if Char.isDigit d then
                number rest (d :: '.' :: acc)

            else
                ( String.fromList (List.reverse acc), chars )

        c :: rest ->
            if Char.isAlphaNum c || c == '_' then
                number rest (c :: acc)

            else
                ( String.fromList (List.reverse acc), chars )

        [] ->
            ( String.fromList (List.reverse acc), [] )


{-| An identifier, possibly dotted (`Nat.succ`), at the start of `chars`.
-}
identifier : List Char -> ( String, List Char )
identifier chars =
    let
        go cs acc =
            case cs of
                '.' :: c :: rest ->
                    if isIdStart c then
                        go rest (c :: '.' :: acc)

                    else
                        ( String.fromList (List.reverse acc), cs )

                c :: rest ->
                    if isIdRest c then
                        go rest (c :: acc)

                    else
                        ( String.fromList (List.reverse acc), cs )

                [] ->
                    ( String.fromList (List.reverse acc), [] )
    in
    case chars of
        c :: rest ->
            go rest [ c ]

        [] ->
            ( "", [] )


startsIdentifier : List Char -> Bool
startsIdentifier chars =
    case chars of
        c :: _ ->
            isIdStart c

        [] ->
            False


spanChars : (Char -> Bool) -> List Char -> ( String, List Char )
spanChars predicate chars =
    let
        go cs acc =
            case cs of
                c :: rest ->
                    if predicate c then
                        go rest (c :: acc)

                    else
                        ( String.fromList (List.reverse acc), cs )

                [] ->
                    ( String.fromList (List.reverse acc), [] )
    in
    go chars []


isSpace : Char -> Bool
isSpace c =
    c == ' ' || c == '\t' || c == '\n' || c == '\u{000D}'


{-| Letters, `_`, Greek (except `λ`, `Π`, `Σ`, which are notation),
Latin letters with accents, letterlike symbols (`ℕ`, `ℝ`, …) and
mathematical alphanumerics.
-}
isIdStart : Char -> Bool
isIdStart c =
    let
        code =
            Char.toCode c
    in
    Char.isAlpha c
        || (c == '_')
        || (code >= 0xC0 && code <= 0x024F && code /= 0xD7 && code /= 0xF7)
        || (code >= 0x0391 && code <= 0x03C9 && c /= 'λ' && c /= 'Π' && c /= 'Σ')
        || (code >= 0x1F00 && code <= 0x1FFE)
        || (code >= 0x2100 && code <= 0x214F)
        || (code >= 0x0001D400 && code <= 0x0001D7FF)


{-| Identifier characters after the first: also digits, `'`, `!`, `?` and
subscripts.
-}
isIdRest : Char -> Bool
isIdRest c =
    let
        code =
            Char.toCode c
    in
    isIdStart c
        || Char.isDigit c
        || List.member c [ '\'', '!', '?' ]
        || (code >= 0x2080 && code <= 0x209C)
        || (code >= 0x1D62 && code <= 0x1D6A)


mergePlain : List ( Kind, String ) -> List ( Kind, String )
mergePlain list =
    List.foldr
        (\( kind, text ) acc ->
            case ( kind, acc ) of
                ( Plain, ( Plain, next ) :: rest ) ->
                    ( Plain, text ++ next ) :: rest

                _ ->
                    ( kind, text ) :: acc
        )
        []
        list


declarationKeywords : List String
declarationKeywords =
    [ "theorem", "lemma", "def", "abbrev", "instance", "structure", "class", "inductive", "axiom", "opaque" ]


keywords : List String
keywords =
    declarationKeywords
        ++ [ "example", "where", "with", "match", "fun", "let", "have", "show", "from", "by", "at", "do", "then", "else", "if", "return", "for", "in", "mut", "unless", "calc", "suffices", "obtain", "namespace", "section", "end", "open", "import", "variable", "universe", "export", "private", "protected", "noncomputable", "partial", "unsafe", "deriving", "extends", "mutual", "set_option", "local", "scoped", "attribute", "macro", "syntax", "macro_rules", "notation", "infix", "infixl", "infixr", "prefix", "postfix", "termination_by", "decreasing_by", "sorry", "Type", "Prop", "Sort" ]
