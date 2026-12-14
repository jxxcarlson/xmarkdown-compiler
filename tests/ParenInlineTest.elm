module ParenInlineTest exposing (suite)

{-| Inline markup inside ordinary parentheses, as in `(like \(x\))`, must
still be parsed: math, emphasis, code and links are not flattened to text.
-}

import AST.Language exposing (Expr(..), Expression)
import Expect
import Parser.Inline.Expression
import Test exposing (Test, describe, test)


{-| A compact rendering of the parse: text as is, math as `$..$`, code as
`` `..` ``, other functions as `name{..}`.
-}
show : String -> String
show str =
    Parser.Inline.Expression.parse 0 str |> List.map showExpr |> String.concat


showExpr : Expression -> String
showExpr expr =
    case expr of
        Text s _ ->
            s

        VFun "math" s _ ->
            "$" ++ s ++ "$"

        VFun "code" s _ ->
            "`" ++ s ++ "`"

        VFun name s _ ->
            name ++ "{" ++ s ++ "}"

        Fun name args _ ->
            name ++ "{" ++ String.concat (List.map showExpr args) ++ "}"

        _ ->
            "?"


suite : Test
suite =
    describe "Inline markup inside parentheses"
        [ test "\\(..\\) math inside parens" <|
            \_ -> show "(like \\(x : \\text{Nat}, y\\)) b" |> Expect.equal "(like $x : \\text{Nat}, y$) b"
        , test "$..$ math inside parens" <|
            \_ -> show "(a $x$ b) c" |> Expect.equal "(a $x$ b) c"
        , test "italic inside parens" <|
            \_ -> show "(a *b* c) d" |> Expect.equal "(a italic{b} c) d"
        , test "bold inside parens" <|
            \_ -> show "(a **b** c) d" |> Expect.equal "(a bold{b} c) d"
        , test "code inside parens" <|
            \_ -> show "(a `b` c) d" |> Expect.equal "(a `b` c) d"
        , test "link inside parens" <|
            \_ -> show "(see [l](https://x.org/a)) d" |> Expect.equal "(see link{l https://x.org/a}) d"
        , test "nested parens with math" <|
            \_ -> show "(a (b) \\(x\\) c) d" |> Expect.equal "(a (b) $x$ c) d"
        , test "unclosed paren with math" <|
            \_ -> show "(a \\(x\\) b" |> Expect.equal "(a $x$ b"
        , test "math right after parens" <|
            \_ -> show "\\(f\\) (b) \\(x\\)" |> Expect.equal "$f$ (b) $x$"
        , test "plain parens are one text" <|
            \_ ->
                Parser.Inline.Expression.parse 0 "(a b)"
                    |> List.map showExpr
                    |> Expect.equal [ "(a b)" ]
        , test "parens then link" <|
            \_ -> show "(a b) and [l](https://x.org/a)" |> Expect.equal "(a b) and link{l https://x.org/a}"
        , test "parens with math then link" <|
            \_ -> show "(a $x$) and [l](https://x.org/a)" |> Expect.equal "(a $x$) and link{l https://x.org/a}"
        , test "math inside square brackets" <|
            \_ -> show "[note \\(x\\)] then \\(y\\)" |> Expect.equal "[note $x$] then $y$"
        ]
