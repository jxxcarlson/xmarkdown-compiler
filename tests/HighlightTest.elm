module HighlightTest exposing (suite)

{-| Syntax highlighting of fenced code blocks: Lean (our own scanner),
the elm-syntax-highlight languages, and the three outputs (view, HTML
export, LaTeX export).
-}

import Expect
import Highlight.Code as Code exposing (Kind(..))
import HTML.Export
import Html
import LaTeX.Export
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import XMarkdown.API


leanExample : String
leanExample =
    String.join "\n"
        [ "theorem leibniz_symm {α : Type} {x y : α} (h : LeibnizEq x y) : LeibnizEq y x :="
        , "  -- Instantiate P with (fun z => LeibnizEq z x)"
        , "  h (fun z => LeibnizEq z x) (fun P hPx => hPx)"
        ]


{-| The non-blank tokens of a highlighted text, line by line.
-}
lines : String -> String -> List (List ( Kind, String ))
lines lang src =
    Code.highlight (Just lang) src
        |> Maybe.withDefault []
        |> List.map (List.map (Tuple.mapSecond String.trim) >> List.filter (\( _, s ) -> s /= ""))


kindsOf : Kind -> List (List ( Kind, String )) -> List String
kindsOf kind =
    List.concat >> List.filter (\( k, _ ) -> k == kind) >> List.map (Tuple.second >> String.trim)


fenced : String -> String -> String
fenced lang src =
    "Above.\n\n```" ++ lang ++ "\n" ++ src ++ "\n```\n\nBelow."


latex : String -> String
latex =
    LaTeX.Export.exportDocument { title = "", authors = [], date = "" }


suite : Test
suite =
    describe "syntax highlighting"
        [ describe "Lean"
            [ test "keywords and sorts" <|
                \_ -> lines "lean" leanExample |> kindsOf Keyword |> Expect.equal [ "theorem", "Type", "fun", "fun" ]
            , test "the declared name" <|
                \_ -> lines "lean" leanExample |> kindsOf Definition |> Expect.equal [ "leibniz_symm" ]
            , test "binder names" <|
                \_ -> lines "lean" leanExample |> kindsOf Parameter |> Expect.equal [ "α", "x", "y", "h" ]
            , test "a line comment" <|
                \_ -> lines "lean" leanExample |> kindsOf Comment |> Expect.equal [ "-- Instantiate P with (fun z => LeibnizEq z x)" ]
            , test "the text is unchanged, line by line" <|
                \_ ->
                    Code.highlight (Just "lean") leanExample
                        |> Maybe.map (List.map (List.map Tuple.second >> String.concat) >> String.join "\n")
                        |> Expect.equal (Just leanExample)
            , test "a nested block comment spans lines" <|
                \_ ->
                    lines "lean" "/- a /- b -/\nc -/ def f := 1"
                        |> Expect.equal
                            [ [ ( Comment, "/- a /- b -/" ) ]
                            , [ ( Comment, "c -/" ), ( Keyword, "def" ), ( Definition, "f" ), ( Plain, ":=" ), ( Number, "1" ) ]
                            ]
            , test "strings, #commands and dotted names" <|
                \_ ->
                    lines "lean" "#eval Nat.succ \"a -- b\""
                        |> Expect.equal [ [ ( Keyword, "#eval" ), ( Plain, "Nat.succ" ), ( Str, "\"a -- b\"" ) ] ]
            , test "a binder needs a colon" <|
                \_ -> lines "lean" "(f x) (y := 1)" |> kindsOf Parameter |> Expect.equal []
            , test "lean4 is an alias" <|
                \_ -> Code.highlight (Just "lean4") "def" |> Expect.notEqual Nothing
            ]
        , describe "elm-syntax-highlight languages"
            [ test "elm" <|
                \_ -> lines "elm" "x = 1" |> kindsOf Number |> Expect.equal [ "1" ]
            , test "python" <|
                \_ -> lines "python" "def f():\n    return 'a'" |> kindsOf Str |> Expect.equal [ "'a'" ]
            , test "the text is unchanged, line by line (python)" <|
                \_ ->
                    Code.highlight (Just "python") "def f(n):\n    # c\n    return n"
                        |> Maybe.map (List.map (List.map Tuple.second >> String.concat) >> String.join "\n")
                        |> Expect.equal (Just "def f(n):\n    # c\n    return n")
            , test "the text is unchanged, line by line (elm)" <|
                \_ ->
                    Code.highlight (Just "elm") "view : Model\nview model = 1\n"
                        |> Maybe.map (List.map (List.map Tuple.second >> String.concat) >> String.join "\n")
                        |> Expect.equal (Just "view : Model\nview model = 1\n")
            , test "an unknown language is not highlighted" <|
                \_ -> Code.highlight (Just "cobol") "MOVE A TO B." |> Expect.equal Nothing
            , test "no language is not highlighted" <|
                \_ -> Code.highlight Nothing "x" |> Expect.equal Nothing
            ]
        , describe "outputs"
            [ test "the view colors tokens and labels the block" <|
                \_ ->
                    XMarkdown.API.compileString XMarkdown.API.defaultCompilerParameters (fenced "lean" leanExample)
                        |> Html.div []
                        |> Query.fromHtml
                        |> Expect.all
                            [ Query.find [ Selector.tag "pre" ] >> Query.has [ Selector.containing [ Selector.text "theorem" ] ]
                            , Query.findAll [ Selector.tag "span", Selector.containing [ Selector.text "leibniz_symm" ] ] >> Query.count (Expect.atLeast 1)
                            , Query.has [ Selector.text "lean" ]
                            ]
            , test "HTML export uses classes" <|
                \_ ->
                    HTML.Export.toTextHtml HTML.Export.WithoutTOC HTML.Export.WithoutSectionNumbers (XMarkdown.API.parse (fenced "lean" leanExample))
                        |> String.contains "<span class=\"xm-hl-keyword\">theorem</span>"
                        |> Expect.equal True
            , test "LaTeX export colors in alltt" <|
                \_ ->
                    let
                        tex =
                            latex (fenced "lean" leanExample)
                    in
                    Expect.all
                        [ \t -> String.contains "\\begin{alltt}" t |> Expect.equal True
                        , \t -> String.contains "\\textcolor{xmhlkeyword}{theorem}" t |> Expect.equal True
                        , \t -> String.contains "\\usepackage{alltt}" t |> Expect.equal True
                        , \t -> String.contains "\\usepackage{xcolor}" t |> Expect.equal True
                        , \t -> String.contains "\\textit{\\textcolor{xmhlcomment}" t |> Expect.equal True
                        ]
                        tex
            , test "LaTeX export escapes braces and backslashes" <|
                \_ ->
                    latex (fenced "lean" "def f := {a}\\b")
                        |> String.contains "\\{a\\}\\textbackslash{}b"
                        |> Expect.equal True
            , test "code without a language stays verbatim in LaTeX" <|
                \_ ->
                    latex (fenced "" "x {y}")
                        |> String.contains "\\begin{verbatim}\nx {y}\n\\end{verbatim}"
                        |> Expect.equal True
            ]
        ]
