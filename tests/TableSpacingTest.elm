module TableSpacingTest exposing (suite)

{-| A table had no space below it, so the text after it sat right against
its bottom border. The table now has the same 18px bottom margin as a
paragraph.
-}

import Expect
import Html
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import XMarkdown.API


suite : Test
suite =
    describe "table spacing"
        [ test "a table has an 18px bottom margin" <|
            \_ ->
                XMarkdown.API.compileString XMarkdown.API.defaultCompilerParameters
                    "| a | b |\n|---|---|\n| 1 | 2 |\n\nBelow."
                    |> Html.div []
                    |> Query.fromHtml
                    |> Query.findAll
                        [ Selector.style "margin-bottom" "18px"
                        , Selector.containing [ Selector.tag "table" ]
                        ]
                    |> Query.count (Expect.equal 1)
        ]
