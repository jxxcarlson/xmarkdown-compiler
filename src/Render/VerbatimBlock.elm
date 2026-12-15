module Render.VerbatimBlock exposing (render)

import AST.Language exposing (ExpressionBlock, Heading(..))
import Either exposing (Either(..))
import Highlight.Code as Code
import Html exposing (Html)
import Html.Attributes
import Render.Helper
import Render.Math
import Render.Theme exposing (RenderSettings)
import XMarkdown.Types exposing (MarkupMsg, Theme)


{-| Render verbatim blocks (code, math, verse, etc.) as Html
-}
render : Int -> RenderSettings -> List (Html.Attribute MarkupMsg) -> ExpressionBlock -> Html MarkupMsg
render count settings attrs block =
    case block.body of
        Right _ ->
            Html.text ""

        Left str ->
            case block.heading of
                Verbatim functionName ->
                    if functionName == "math" then
                        -- Render as display math, not code
                        Render.Math.displayedMath count attrs { block | body = Either.Left str }

                    else
                        -- Render as code: a panel (light or dark with the
                        -- theme), labelled with the language if the fence
                        -- names one, its text syntax highlighted when the
                        -- language is one Highlight.Code knows
                        let
                            blockId =
                                "e-" ++ String.fromInt block.meta.lineNumber ++ "." ++ String.fromInt count

                            indentPx =
                                String.fromInt settings.leftIndentation ++ "px"

                            theme =
                                settings.theme

                            language =
                                List.head block.args

                            label =
                                case language of
                                    Just lang ->
                                        [ Html.div
                                            [ Html.Attributes.style "color" (Code.labelColor theme)
                                            , Html.Attributes.style "font-size" "0.85em"
                                            , Html.Attributes.style "margin-bottom" "8px"
                                            ]
                                            [ Html.text lang ]
                                        ]

                                    Nothing ->
                                        []

                            content =
                                case Code.highlight language str of
                                    Just lines ->
                                        lines
                                            |> List.map (List.map (token theme))
                                            |> List.intersperse [ Html.text "\n" ]
                                            |> List.concat

                                    Nothing ->
                                        [ Html.text str ]
                        in
                        Html.div
                            [ Html.Attributes.style "margin-left" indentPx

                            -- spaced like a paragraph: nothing above, 18px
                            -- below, so the space above (the previous
                            -- block's bottom margin) matches the space below
                            , Html.Attributes.style "margin-bottom" "18px"
                            , Html.Attributes.style "background" (Code.panelBackground theme)
                            , Html.Attributes.style "border" ("1px solid " ++ Code.panelBorder theme)
                            , Html.Attributes.style "border-radius" "8px"
                            , Html.Attributes.style "padding" "12px 16px"
                            ]
                            (label
                                ++ [ Html.pre
                                        ([ Html.Attributes.id blockId
                                         , Html.Attributes.attribute "data-line-number" (String.fromInt block.meta.lineNumber)
                                         , Html.Attributes.style "padding" "0"
                                         , Html.Attributes.style "margin" "0"
                                         , Html.Attributes.style "color" (Code.color theme Code.Plain)
                                         , Html.Attributes.style "overflow-x" "auto"
                                         , Html.Attributes.style "font-size" "0.9em"
                                         , Render.Helper.codeFont
                                         ]
                                            ++ attrs
                                        )
                                        [ Html.code [ Render.Helper.codeFont ] content ]
                                   ]
                            )

                _ ->
                    Html.text ""


token : Theme -> Code.Token -> Html MarkupMsg
token theme ( kind, text ) =
    case kind of
        Code.Plain ->
            Html.text text

        _ ->
            Html.span
                (Html.Attributes.style "color" (Code.color theme kind)
                    :: (if Code.isItalic kind then
                            [ Html.Attributes.style "font-style" "italic" ]

                        else
                            []
                       )
                )
                [ Html.text text ]
