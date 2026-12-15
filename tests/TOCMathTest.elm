module TOCMathTest exposing (suite)

{-| The table of contents kept only the plain text of a heading, so math
in a heading such as `# Why $0:"Nat"$ is not a proof of $"Nat"$` was
missing from it. Math is now rendered there as in the body.
-}

import Expect
import Html
import Test exposing (Test, describe, test)
import Test.Html.Query as Query
import Test.Html.Selector as Selector
import XMarkdown.API


suite : Test
suite =
    describe "math in the table of contents"
        [ test "math in a heading appears in the TOC" <|
            \_ ->
                XMarkdown.API.compileOutput XMarkdown.API.defaultCompilerParameters
                    "# Why $0:\"Nat\"$ is not a proof of $\"Nat\"$\n\nText.\n\n## Second\n\nMore."
                    |> XMarkdown.API.viewTOC
                    |> Html.div []
                    |> Query.fromHtml
                    |> Query.findAll [ Selector.tag "math-text" ]
                    |> Query.count (Expect.equal 2)
        , test "the text around the math is kept" <|
            \_ ->
                XMarkdown.API.compileOutput XMarkdown.API.defaultCompilerParameters
                    "# Why $x$ is not a proof\n\nText.\n\n## Second\n\nMore."
                    |> XMarkdown.API.viewTOC
                    |> Html.div []
                    |> Query.fromHtml
                    |> Query.has [ Selector.text "Why ", Selector.text " is not a proof" ]
        , test "bold in a heading keeps its text" <|
            \_ ->
                XMarkdown.API.compileOutput XMarkdown.API.defaultCompilerParameters
                    "# A **bold** word\n\nText.\n\n## Second\n\nMore."
                    |> XMarkdown.API.viewTOC
                    |> Html.div []
                    |> Query.fromHtml
                    |> Query.has [ Selector.text "bold" ]
        ]
