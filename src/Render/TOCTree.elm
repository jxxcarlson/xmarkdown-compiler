module Render.TOCTree exposing
    ( ViewParameters
    , view
    )

import AST.ASTTools
import AST.Forest exposing (Forest)
import AST.Language exposing (ExpressionBlock)
import Dict
import Either
import Html exposing (Html)
import Html.Attributes
import Html.Events
import Json.Decode
import Render.Expression
import Render.Theme
import XMarkdown.Types exposing (MarkupMsg(..), Theme)


type alias ViewParameters =
    { selectedId : String
    , counter : Int
    , attr : List (Html.Attribute MarkupMsg)
    , settings : Render.Theme.RenderSettings
    }


view : Theme -> ViewParameters -> Forest ExpressionBlock -> List (Html MarkupMsg)
view theme viewParameters documentAst =
    let
        tocAST : List ExpressionBlock
        tocAST =
            AST.ASTTools.tableOfContents documentAst
    in
    [ Html.ul
        [ Html.Attributes.style "padding-left" "0"
        , Html.Attributes.style "margin-left" "0"
        ]
        (List.map (renderTocItem theme viewParameters.counter viewParameters.settings.numberToLevel) tocAST)
    ]


{-| Render a single TOC item with the actual heading text
-}
renderTocItem : Theme -> Int -> Int -> ExpressionBlock -> Html MarkupMsg
renderTocItem theme editCount numberToLevel block =
    let
        headingExprs =
            case block.body of
                Either.Right exprs ->
                    exprs

                Either.Left _ ->
                    []

        headingText =
            List.map plainText headingExprs |> String.concat

        level : Int
        level =
            Dict.get "level" block.properties
                |> Maybe.andThen String.toInt
                |> Maybe.withDefault 1

        sectionNumber =
            if numberToLevel > 0 && level <= numberToLevel then
                Dict.get "label" block.properties |> Maybe.withDefault ""

            else
                ""

        title =
            if String.isEmpty (String.trim headingText) then
                [ Html.text "Untitled" ]

            else
                List.map (renderHeadingExpr theme) headingExprs

        display =
            if String.isEmpty sectionNumber then
                title

            else
                Html.text (sectionNumber ++ " ") :: title

        indent =
            16 + (level - 1) * 14

        liStyle =
            [ Html.Attributes.style "margin-left" (String.fromInt indent ++ "px")
            , Html.Attributes.style "margin-bottom" "8px"
            , Html.Attributes.style "list-style-type" "none"
            ]
    in
    let
        elementId =
            "e-" ++ String.fromInt block.meta.lineNumber ++ "." ++ String.fromInt editCount
    in
    Html.li liStyle
        [ Html.a
            [ Html.Attributes.href ("#" ++ elementId)
            , Html.Attributes.style "color" (Render.Theme.themedColor .link theme)
            , Html.Events.preventDefaultOn "click"
                (Json.Decode.succeed ( SelectId elementId, True ))
            ]
            display
        ]


{-| A piece of a heading in the TOC: math is rendered as in the body; other
markup (bold, italic, links, …) is shown as its plain text.
-}
renderHeadingExpr : Theme -> AST.Language.Expression -> Html MarkupMsg
renderHeadingExpr theme expr =
    case expr of
        AST.Language.VFun name _ _ ->
            if isMath name then
                Render.Expression.render theme 0 [] expr

            else
                Html.text (plainText expr)

        AST.Language.Fun name _ _ ->
            if isMath name then
                Render.Expression.render theme 0 [] expr

            else
                Html.text (plainText expr)

        _ ->
            Html.text (plainText expr)


isMath : String -> Bool
isMath name =
    List.member name [ "math", "m", "chem" ]


plainText : AST.Language.Expression -> String
plainText expr =
    case expr of
        AST.Language.Text text _ ->
            text

        AST.Language.VFun _ content _ ->
            content

        AST.Language.Fun "link" args _ ->
            -- link{label url}: show the label
            args |> List.map plainText |> String.concat |> String.words |> List.reverse |> List.drop 1 |> List.reverse |> String.join " "

        AST.Language.Fun _ args _ ->
            List.map plainText args |> String.concat

        AST.Language.ExprList _ args _ ->
            List.map plainText args |> String.concat
