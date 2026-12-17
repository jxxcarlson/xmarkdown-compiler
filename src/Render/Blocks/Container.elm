module Render.Blocks.Container exposing (registerRenderers)

import AST.Acc exposing (Accumulator)
import AST.Language exposing (Expression, ExpressionBlock)
import Dict
import Either
import Html exposing (Html)
import Html.Attributes
import Render.BlockRegistry exposing (BlockRegistry)
import Render.Expression
import Render.List
import Render.Theme exposing (RenderSettings)
import XMarkdown.Types exposing (MarkupMsg)


{-| Lists are spaced like other blocks: nothing above, and below them the
same space as between two paragraphs. (The last item of a bulleted or
numbered list already has 4px below it; see makeItem.)
-}
listMargin : String
listMargin =
    "0 0 17px 0"


registerRenderers : BlockRegistry -> BlockRegistry
registerRenderers registry =
    Render.BlockRegistry.registerBatch
        [ ( "itemList", itemList )
        , ( "numberedList", numberedList )
        , ( "descriptionList", descriptionList )
        ]
        registry


{-| An item of a bulleted list, at nesting level `depth`.
-}
makeItem : RenderSettings -> Int -> Html MarkupMsg -> Html MarkupMsg
makeItem settings depth =
    makeMarkedItem settings depth (Render.List.bulletSymbol settings.theme depth)


{-| A list item at nesting level `depth`, after `marker` (a bullet or a number).
-}
makeMarkedItem : RenderSettings -> Int -> Html MarkupMsg -> Html MarkupMsg -> Html MarkupMsg
makeMarkedItem settings depth marker x =
    Html.div
        [ Html.Attributes.style "display" "flex"
        , Html.Attributes.style "align-items" "flex-start"
        , Html.Attributes.style "margin-bottom" "4px"
        , Html.Attributes.style "gap" "8px"
        , Html.Attributes.style "paddingLeft" (String.fromInt (depth * settings.leftIndentation) ++ "px")
        ]
        [ Html.div
            [ Html.Attributes.style "flex-shrink" "0"
            , Html.Attributes.style "display" "flex"
            , Html.Attributes.style "align-items" "center"
            , Html.Attributes.style "height" "1.4em"
            ]
            [ marker ]
        , Html.div
            [ Html.Attributes.style "flex-grow" "1"
            , Html.Attributes.style "line-height" "1.4"
            ]
            [ x ]
        ]


{-| Render an item list
-}
itemList : Int -> Accumulator -> Int -> RenderSettings -> List (Html.Attribute MarkupMsg) -> ExpressionBlock -> Html MarkupMsg
itemList _ _ depth settings attrs block =
    let
        content =
            case block.body of
                Either.Right exprs ->
                    let
                        levels =
                            List.map itemLevel exprs

                        renderItem : Int -> AST.Language.Expression -> Html MarkupMsg
                        renderItem lev_ expr_ =
                            (Render.Expression.render settings.theme depth attrs >> makeItem settings lev_) expr_
                    in
                    Html.div [] (List.map2 renderItem levels exprs)

                Either.Left _ ->
                    Html.text ""
    in
    Html.div
        [ Html.Attributes.style "flex-grow" "1"
        , Html.Attributes.style "margin" listMargin
        ]
        [ content ]


{-| The nesting level of a list item: its indentation, two spaces a level.
-}
itemLevel : Expression -> Int
itemLevel expr =
    case expr of
        AST.Language.ExprList k _ _ ->
            k // 2

        _ ->
            0


{-| Render a numbered list: consecutive `. item` lines. Items are numbered
1, 2, 3 at the top level, a, b, c one level in, then i, ii, iii (as
Render.List.numbered numbers items separated by blank lines). A level's count
starts again after a shallower item.
-}
numberedList : Int -> Accumulator -> Int -> RenderSettings -> List (Html.Attribute MarkupMsg) -> ExpressionBlock -> Html MarkupMsg
numberedList _ _ depth settings attrs block =
    let
        renderItem ( level, number, expr ) =
            makeMarkedItem settings
                level
                (Html.text (Render.List.formatListNumber level number ++ "."))
                (Render.Expression.render settings.theme depth attrs expr)

        -- (level, number at that level, item), counting per level
        numberItems exprs =
            List.foldl
                (\expr ( counts, acc ) ->
                    let
                        level =
                            itemLevel expr

                        number =
                            Dict.get level counts |> Maybe.withDefault 0 |> (+) 1

                        newCounts =
                            counts |> Dict.filter (\l _ -> l <= level) |> Dict.insert level number
                    in
                    ( newCounts, ( level, number, expr ) :: acc )
                )
                ( Dict.empty, [] )
                exprs
                |> Tuple.second
                |> List.reverse

        content =
            case block.body of
                Either.Right exprs ->
                    List.map renderItem (numberItems exprs)

                Either.Left _ ->
                    [ Html.text "" ]
    in
    Html.ol (Html.Attributes.style "margin" listMargin :: attrs) content


{-| Render a description list
-}
descriptionList : Int -> Accumulator -> Int -> RenderSettings -> List (Html.Attribute MarkupMsg) -> ExpressionBlock -> Html MarkupMsg
descriptionList _ _ depth settings attrs block =
    let
        content =
            case block.body of
                Either.Right exprs ->
                    List.map (Render.Expression.render settings.theme depth attrs) exprs

                Either.Left _ ->
                    [ Html.text "" ]
    in
    Html.dl (Html.Attributes.style "margin" "0 0 18px 0" :: attrs) [ Html.dt [] content ]
