import pytest

from scripts.rex_types import Declarations, Generator, SchemaTypes


def test_required_and_nullable_fields() -> None:
    schema = SchemaTypes.closed({"name": {"type": "string"}, "count": {"type": ["integer", "null"]}}, required=["name"])
    converter = SchemaTypes(schema, "Example")

    assert converter.type_for(schema) == "Example"
    assert converter.classes["Example"] == ["---@class (exact) Example", "---@field name string", "---@field count? integer|nil"]


def test_recursive_reference() -> None:
    schema = {"type": "object", "properties": {"next": {"$ref": "#"}}}
    converter = SchemaTypes(schema, "Node")
    converter.type_for(schema)

    assert "---@field next? Node" in converter.classes["Node"]


def test_unknown_schema_rejected() -> None:
    with pytest.raises(ValueError, match="unsupported schema keywords"):
        SchemaTypes({"type": "string", "futureKeyword": True}, "NewSchema")


def test_with_layouts_types_nested_layouts_in_a_copy() -> None:
    layout = {"type": ["object", "null"]}
    schema = {"type": "object", "properties": {"windows": {"type": "array", "items": {"type": "object", "properties": {"layout": layout}}}}}
    windows = Generator.with_layouts(schema)["properties"]["windows"]

    assert windows["items"]["properties"]["layout"]["x-lua-type"] == "Rex.Layout|nil"
    assert "x-lua-type" not in layout


def test_overloaded_target_becomes_one_callable_field() -> None:
    declarations = Declarations()
    declarations.add("api.call", 'name: "a"', "integer", "Doc.")
    declarations.add("api.call", "name: string", "any")
    declarations.add("api.id", "", "string")

    assert (
        declarations.api_class("Api", ["api.call", "api.id"])
        == """---@class Api.CallFunction
---@overload fun(name: "a"): integer
---@overload fun(name: string): any

---@class Api
---@field call Api.CallFunction Doc.
---@field id fun(): string
local _ = {}
"""
    )
