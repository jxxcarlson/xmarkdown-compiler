module BlockSpacingTest exposing (suite)

{-| Quotations and code blocks had more space above than below (34px vs
16px, 32px vs 14px): blocks are flex items, so margins do not collapse, and
the default top margin of the inner `<p>` or `<pre>` added to the previous
paragraph's 18px bottom margin. Like a paragraph, they now have no margin
above and 18px below.
-}

import Expect
import Html
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import XMarkdown.API
import XMarkdown.Types


html : String -> Query.Single XMarkdown.Types.MarkupMsg
html src =
    XMarkdown.API.compileString XMarkdown.API.defaultCompilerParameters src
        |> Html.div []
        |> Query.fromHtml


suite : Test
suite =
    describe "spacing of quotations and code blocks"
        [ test "a quotation has an 18px bottom margin" <|
            \_ ->
                html "Above.\n\n> A quote.\n\nBelow."
                    |> Query.findAll [ Selector.style "margin-bottom" "18px", Selector.containing [ Selector.text "A quote." ] ]
                    |> Query.count (Expect.atLeast 1)
        , test "the paragraph inside a quotation has no margin" <|
            \_ ->
                html "Above.\n\n> A quote.\n\nBelow."
                    |> Query.find [ Selector.tag "p", Selector.style "font-style" "italic" ]
                    |> Query.has [ Selector.style "margin" "0" ]
        , test "a code block has an 18px bottom margin" <|
            \_ ->
                html "Above.\n\n```\ncode\n```\n\nBelow."
                    |> Query.findAll [ Selector.style "margin-bottom" "18px", Selector.containing [ Selector.tag "pre" ] ]
                    |> Query.count (Expect.equal 1)
        , test "the pre of a code block has no margin" <|
            \_ ->
                html "Above.\n\n```\ncode\n```\n\nBelow."
                    |> Query.find [ Selector.tag "pre" ]
                    |> Query.has [ Selector.style "margin" "0" ]
        ]
