module Parser.Inline.Match exposing (closesGroup, reducible)

import Parser.Inline.Symbol exposing (Symbol(..))


reducible : List Symbol -> Bool
reducible symbols =
    case List.head symbols of
        Just M ->
            List.head (List.reverse (List.drop 1 symbols)) == Just M

        Just ML ->
            List.head (List.reverse (List.drop 1 symbols)) == Just MR

        Just C ->
            List.head (List.reverse (List.drop 1 symbols)) == Just C

        Just SBold ->
            List.head (List.reverse (List.drop 1 symbols)) == Just SBold

        Just SItalic ->
            List.head (List.reverse (List.drop 1 symbols)) == Just SItalic

        Just SImage ->
            symbols == [ SImage, LBracket, RBracket, LParen, RParen ]

        Just LBracket ->
            if symbols == [ LBracket, RBracket, LParen, RParen ] then
                True

            else
                False

        -- a parenthesized group, possibly holding math, emphasis, code or
        -- links: reducible once its parentheses balance
        Just LParen ->
            closesGroup LParen RParen symbols

        _ ->
            reducibleF symbols


{-| The symbols open with `open` and end with the `close` that balances it.
-}
closesGroup : Symbol -> Symbol -> List Symbol -> Bool
closesGroup open close symbols =
    let
        count s =
            List.length (List.filter ((==) s) symbols)
    in
    List.head symbols == Just open && List.head (List.reverse symbols) == Just close && count open == count close


reducibleF : List Symbol -> Bool
reducibleF symbols =
    symbols
        == [ LBracket, RBracket, LParen, RParen ]
        || symbols
        == [ LParen, RParen ]


