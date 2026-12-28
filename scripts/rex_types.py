#!/usr/bin/env python3

"""Generate EmmyLua definitions for the installed Rex API into modules/dev/rex/types.

Reads metadata only: it never reloads configuration, invokes actions or alters sessions.
"""

import json
import re
import subprocess
import textwrap

from collections.abc import Iterable, Iterator
from copy import deepcopy
from dataclasses import dataclass, field
from pathlib import Path
from types import MappingProxyType
from typing import Annotated, Any, Literal

import typer

from rich.console import Console

REX = Path(__file__).resolve().parent.parent / "modules/dev/rex"
TYPES = REX / "types"

# Lua-only declarations and event fields, which the CLI metadata doesn't describe.
TEMPLATE = REX / "rex-core.lua.in"

# Any: JSON documents whose shape is only known by inspecting them.
type Json = dict[str, Any]

out = Console(highlight=False, soft_wrap=True)
err = Console(stderr=True, highlight=False, markup=False, soft_wrap=True)


class Lua:
    """Render Lua literals, type expressions and annotations."""

    KEYWORDS = frozenset(
        {
            *("and", "break", "do", "else", "elseif", "end", "false", "for", "function", "goto", "if"),
            *("in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "until", "while"),
        }
    )

    @staticmethod
    def pascal(name: str) -> str:
        """Convert a dotted or snake_case name to PascalCase."""

        if not (parts := re.findall(r"[A-Za-z0-9]+", name)):
            raise ValueError(f"Cannot derive a type name from {name!r}")

        return "".join(part[:1].upper() + part[1:] for part in parts)

    @staticmethod
    def literal(value: object) -> str:
        """Render a scalar as a Lua literal type."""

        match value:
            case None:
                return "nil"
            case str() | bool() | int() | float():
                return json.dumps(value, ensure_ascii=False)
            case _:
                raise ValueError(f"EmmyLua cannot represent this enum/const: {value!r}")

    @staticmethod
    def union(types: Iterable[str]) -> str:
        """Join distinct types; any absorbs the rest."""
        return "any" if "any" in (unique := dict.fromkeys(types)) else "|".join(unique)

    @staticmethod
    def nullable(name: str) -> str:
        """Add nil to a type unless it already allows it."""
        return name if name == "any" or "nil" in name.split("|") else f"{name}|nil"

    @staticmethod
    def comments(text: str) -> list[str]:
        """Wrap text into doc comment lines, keeping its line breaks."""

        return [
            f"--- {line}" if line else "---"
            for paragraph in text.splitlines()
            for line in textwrap.wrap(paragraph, width=96, break_long_words=False, break_on_hyphens=False) or [""]
        ]

    @staticmethod
    def field(name: str, type_name: str, doc: str = "", *, optional: bool = False) -> str:
        """Render a class field, quoting names that are not Lua identifiers."""
        label = name if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", name) and name not in Lua.KEYWORDS else f"[{Lua.literal(name)}]"

        return f"---@field {label}{'?' if optional else ''} {type_name} {doc}".rstrip()


@dataclass
class SchemaTypes:
    """Translate one schema document; references are scoped to that document."""

    CONSTRAINTS = MappingProxyType(
        {
            "minimum": "Minimum",
            "maximum": "Maximum",
            "exclusiveMinimum": "Greater than",
            "exclusiveMaximum": "Less than",
            "multipleOf": "Multiple of",
            "minItems": "Minimum items",
            "maxItems": "Maximum items",
            "uniqueItems": "Unique items",
            "minLength": "Minimum length",
            "maxLength": "Maximum length",
            "pattern": "Pattern",
            "minProperties": "Minimum properties",
            "maxProperties": "Maximum properties",
            "format": "Format",
            "default": "Default",
        }
    )

    # Unknown keywords fail generation instead of silently weakening future schemas.
    SUPPORTED = frozenset(CONSTRAINTS) | {
        "$schema",
        "$id",
        "$anchor",
        "$ref",
        "$defs",
        "definitions",
        "type",
        "properties",
        "required",
        "additionalProperties",
        "items",
        "anyOf",
        "oneOf",
        "enum",
        "const",
        "title",
        "description",
        "examples",
        "deprecated",
        "readOnly",
        "writeOnly",
        "x-lua-type",
    }

    root: Json
    name: str
    classes: dict[str, list[str]] = field(default_factory=dict, init=False)
    _names: dict[int, str] = field(default_factory=dict, init=False)
    _schemas: dict[str, Json] = field(default_factory=dict, init=False)
    _anchors: dict[str, Json] = field(default_factory=dict, init=False)

    def __post_init__(self) -> None:
        self._index(self.root, self.name)

    @property
    def lines(self) -> list[str]:
        """The classes added so far, each followed by a blank line."""
        return [line for block in self.classes.values() for line in (*block, "")]

    @staticmethod
    def closed(properties: Json, required: Iterable[str] | None = None) -> Json:
        """Build a closed object schema whose properties are all required by default."""
        return {
            "type": "object",
            "properties": properties,
            "required": list(properties if required is None else required),
            "additionalProperties": False,
        }

    @classmethod
    def describe(cls, schema: object) -> str:
        """Summarize a schema's description and constraints on one line."""
        if not isinstance(schema, dict):
            return ""

        parts = [
            schema.get("description") or "",
            *(f"{label}: {json.dumps(schema[key], ensure_ascii=False)}." for key, label in cls.CONSTRAINTS.items() if key in schema),
            "Deprecated." if schema.get("deprecated") else "",
        ]

        return " ".join(" ".join(parts).split())

    # Any: schemas are matched by shape, including the booleans JSON Schema allows.
    def type_for(self, schema: Any) -> str:
        """Return the Lua type of a schema, adding the classes it needs to classes."""
        match schema:
            case True:
                return "any"
            case {"x-lua-type": name}:
                return str(name)
            case {"$ref": ref}:
                if siblings := schema.keys() - {"$ref", "description", "title"}:
                    raise ValueError(f"Unsupported constraints alongside $ref: {siblings}")

                return self.type_for(self._resolve(ref))
            case {"const": value}:
                return Lua.literal(value)
            case {"enum": values}:
                return Lua.union(map(Lua.literal, values))
            case {"anyOf": children} | {"oneOf": children}:
                if "type" in schema or "properties" in schema:
                    raise ValueError("Constrained unions need an explicit conversion")

                return Lua.union(map(self.type_for, children))
            case dict():
                if (kinds := schema.get("type", "object" if "properties" in schema else None)) is None:
                    return "any"

                return Lua.union(self._kind(schema, kind) for kind in (kinds if isinstance(kinds, list) else [kinds]))
            case _:
                raise ValueError(f"Unsupported schema: {schema!r}")

    def _index(self, schema: Any, name: str) -> None:
        match schema:
            case True:
                return
            case False:
                raise ValueError(f"{name}: a false schema has no EmmyLua type")
            case dict():
                pass
            case _:
                raise ValueError(f"{name}: expected a JSON Schema object")

        if unknown := schema.keys() - self.SUPPORTED:
            raise ValueError(f"{name}: unsupported schema keywords: {sorted(unknown)}")

        if self._schemas.setdefault(name, schema) != schema:
            raise ValueError(f"Conflicting generated type name: {name}")

        self._names[id(schema)] = name

        if (anchor := schema.get("$anchor")) and self._anchors.setdefault(anchor, schema) != schema:
            raise ValueError(f"{name}: conflicting anchor {anchor!r}")

        for key in ("properties", "$defs", "definitions"):
            for child_name, child in schema.get(key, {}).items():
                self._index(child, f"{name}.{Lua.pascal(child_name)}")

        for key, suffix in (("items", "Item"), ("additionalProperties", "Value")):
            if isinstance(child := schema.get(key), dict):
                self._index(child, name + suffix)
            elif key == "items" and key in schema and not isinstance(child, bool):
                raise ValueError(f"{name}: unsupported array items schema")

        for key in ("anyOf", "oneOf"):
            for index, child in enumerate(schema.get(key, []), 1):
                self._index(child, f"{name}.Variant{index}")

    def _resolve(self, ref: str) -> Json:
        if ref == "#":
            return self.root

        if ref.startswith("#") and (anchored := self._anchors.get(ref[1:])) is not None:
            return anchored

        raise ValueError(f"Unresolved or external schema reference: {ref}")

    def _kind(self, schema: Json, kind: str) -> str:
        match kind:
            case "null":
                return "nil"
            case "string" | "boolean" | "number" | "integer":
                return kind
            case "array":
                return self._array(schema)
            case "object":
                return self._object(schema)
            case _:
                raise ValueError(f"Unsupported JSON Schema type: {kind!r}")

    def _array(self, schema: Json) -> str:
        item = self.type_for(schema.get("items", {}))

        if isinstance(size := schema.get("minItems"), int) and size == schema.get("maxItems") and 0 < size <= 16:
            return f"[{', '.join([item] * size)}]"

        return f"({item})[]" if "|" in item else f"{item}[]"

    def _object(self, schema: Json) -> str:
        properties = schema.get("properties", {})
        additional = schema.get("additionalProperties", True)

        if not properties and additional is not False:
            return f"table<string, {self.type_for(additional)}>"

        if (name := self._names[id(schema)]) in self.classes:
            return name

        # Registered before visiting fields, so a self-reference finds this class.
        lines = self.classes[name] = Lua.comments(self.describe(schema))
        lines.append(f"---@class{' (exact)' if additional is False else ''} {name}")

        required = schema.get("required", [])

        for child_name, child in properties.items():
            lines.append(Lua.field(child_name, self.type_for(child), self.describe(child), optional=child_name not in required))

        if additional is not False:
            lines.append(f"---@field [string] {self.type_for(additional)}")

        return name


@dataclass(frozen=True)
class Args:
    """The args parameter of a call."""

    type_name: str = "table<string, any>"
    optional: bool = True

    def __str__(self) -> str:
        return f"args{'?' if self.optional else ''}: {self.type_name}"


@dataclass(frozen=True)
class Signature:
    """One way to call an API function."""

    parameters: str
    returns: str = ""
    doc: str = ""

    def __str__(self) -> str:
        return f"fun({self.parameters})" + (f": {self.returns}" if self.returns else "")


@dataclass
class Declarations:
    """API function signatures, keyed by their dotted Lua name."""

    # Overloaded functions describe the function here rather than one signature.
    DOCS = MappingProxyType(
        {
            "rex.call": "Call a server API method. Failure returns nil and an error message.",
            "rex.bind": "Bind a key to an action or callback. Return true from a callback to handle the key.",
            "rex.invoke": "Invoke a custom or block action. The action defines the returned value.",
            "rex.on": "Register a script event handler. The callback receives (ctx, ev).",
            "rex.wait": 'Wait for a script event. Filters receive (ev, ctx); timeout returns nil, "timeout".',
            "rex.client.queue": "Queue a client action from an action, or perform it immediately in a script.",
            "rex.block.call": "Call a block method. Omitted session_id and block_id use the current context.",
            "Rex.RemoteBlock.call": "Call a block method on another server. Both session_id and block_id are required.",
        }
    )

    signatures: dict[str, list[Signature]] = field(default_factory=dict)

    def add(self, target: str, parameters: str, returns: str = "", doc: str = "") -> None:
        """Declare a signature; EmmyLua takes the first one that fits."""
        self.signatures.setdefault(target, []).append(Signature(parameters, returns, doc))

    def under(self, prefix: str) -> list[str]:
        """List the declared targets that start with a prefix."""
        return [target for target in self.signatures if target.startswith(prefix)]

    def api_class(self, name: str, targets: Iterable[str]) -> str:
        """Declare one field per target, typed as a callable class when overloaded.

        EmmyLua reads repeated fields as a union, which it refuses to pass as a
        function value, as in pcall(rex.block.call, ...).
        """
        callables: list[str] = []
        fields: list[str] = []

        for target in targets:
            label = target.rpartition(".")[2]
            type_name = str((signatures := self.signatures[target])[0])

            if len(signatures) > 1:
                type_name = f"{name}.{Lua.pascal(label)}Function"
                callables += [f"---@class {type_name}", *(f"---@overload {signature}" for signature in signatures), ""]

            fields.append(Lua.field(label, type_name, self.DOCS.get(target, " ".join(signatures[0].doc.split()))))

        return "\n".join([*callables, f"---@class {name}", *fields, "local _ = {}", ""])


@dataclass
class TypeFile:
    """A definition file under construction."""

    lines: list[str]

    def alias(self, name: str, names: Iterable[str]) -> None:
        """Expose known names for completion and accept names outside the snapshot."""
        self.lines += [f"---@alias {name}", *(f"---| {Lua.literal(known)}" for known in sorted(set(names))), "---| string", ""]

    def schema(self, schema: Json, name: str) -> str:
        """Add a schema's classes and return its type."""
        converter = SchemaTypes(schema, name)
        type_name = converter.type_for(schema)
        self.lines += converter.lines

        return type_name

    def args(self, schema: Json, name: str) -> Args:
        """Add an argument schema's classes and return the parameter."""
        return Args(self.schema(schema, name), optional=not schema.get("required"))

    def returns(self, schema: Json | None, name: str) -> str:
        """Add a result schema's classes and return the (result, error) types."""
        return f"{'any' if schema is None else Lua.nullable(self.schema(schema, name))}, string|nil"


@dataclass(frozen=True)
class Method:
    """A server or block method; a missing schema is None."""

    name: str
    description: str
    input: Json | None
    output: Json | None

    @classmethod
    def parse(cls, data: Json, input_key: str = "input_schema") -> Method:
        """Read a method from CLI metadata."""
        return cls(data["name"], data.get("description", data["name"]), data.get(input_key), data.get("output_schema"))


@dataclass(frozen=True)
class Event:
    """An event a script can handle."""

    CONTEXTS = MappingProxyType({"block": "Rex.BlockContext", "session": "Rex.SessionContext", "server": "Rex.Context"})

    name: str
    scope: Literal["block", "session", "server"]
    schema: Json
    creator: str = ""

    @property
    def names(self) -> list[str]:
        """The full event name, then the short name terminal events also answer to."""
        if not self.creator:
            return [self.name]

        return [f"{self.creator}.{self.name}", *([self.short_name] if self.creator == "com.superlogical.terminal" else [])]

    @property
    def short_name(self) -> str:
        """The name prefixed by the last part of its creator."""
        return f"{self.creator.rpartition('.')[2]}.{self.name}" if self.creator else self.name

    @classmethod
    def builtin(cls, client: Json) -> Iterator[Event]:
        """Yield documented session and server events, which have no CLI schema."""
        string = {"type": "string"}
        number = {"type": "integer"}
        principal = client["properties"]["principal"]

        session: dict[str, Json] = {
            "window_created": {"window_id": string, "label": string},
            "window_closed": {"window_id": string},
            "window_label_changed": {"window_id": string, "label": string},
            "active_window_changed": {"window_id": string},
            "block_created": {"block_id": string},
            "block_closed": {"block_id": string},
            "session_label_changed": {"label": string},
            "session_view_changed": {"revision": number},
            "client_connected": {"client_id": string, "principal": principal, "connected_at": string},
            "client_disconnected": {"client_id": string, "principal": principal},
            "client_connection_changed": {"client_id": string, "principal": principal, "connection_state": {"enum": ["connected", "lost"]}},
            "creator_changed": {},
        }

        server: dict[str, Json] = {
            "session_created": {"session": SchemaTypes.closed({"session_id": string, "label": string})},
            "session_destroyed": {"session_id": string},
            "client_joined": {"client": client},
            "client_left": {"client_id": string},
            "client_changed": {"client": client},
            "keymap_changed": {"generation": number, "hash": string},
            "hosts_changed": {"hash": string},
            "tailscale_status_changed": {},
        }

        yield from (cls(name, "session", SchemaTypes.closed(properties)) for name, properties in session.items())
        yield from (cls(name, "server", SchemaTypes.closed(properties)) for name, properties in server.items())


@dataclass(frozen=True)
class RexCLI:
    """Run the Rex CLI against a server that is already up."""

    binary: str

    def json(self, *arguments: str) -> Json:
        """Run a command and return the JSON object it prints."""
        result = subprocess.run([self.binary, "--autostart=false", *arguments], check=True, capture_output=True, text=True, timeout=30)

        if not isinstance(value := json.loads(result.stdout), dict):
            raise TypeError("Expected a JSON object from Rex")

        return value

    def app(self, client: str | None) -> str:
        """Return the client ID of the app to describe.

        Raises:
            ValueError: The client matches no single app, or it was omitted while
                the connected apps differ in version.
        """
        apps = [app for app in self.json("client", "ls", "--json")["clients"] if (app.get("info") or {}).get("kind") == "app"]

        if client:
            if len(apps := [app for app in apps if client in (app["client_id"], app["info"].get("label"))]) != 1:
                raise ValueError("--client must uniquely identify a connected app")
        elif len({(app["info"].get("platform"), app["info"].get("version")) for app in apps}) != 1:
            raise ValueError("Connect a Rex app, or select one with --client when their versions differ")

        return str(apps[0]["client_id"])


@dataclass(frozen=True)
class Snapshot:
    """The API of a running Rex server and app."""

    # Only inspects function values, never calls them.
    PROBE = """
local functions, seen = {}, {}
local function walk(t, prefix)
  if seen[t] then return end
  seen[t] = true
  local mt = getmetatable(t)
  if type(mt) == "table" and type(mt.__call) == "function" then functions[#functions+1]=prefix end
  for k,v in pairs(t) do
    if type(k) == "string" then
      local name=prefix.."."..k
      if type(v) == "function" then functions[#functions+1]=name
      elseif type(v) == "table" then walk(v,name) end
    end
  end
end
walk(rex,"rex")
for _,name in ipairs(CANDIDATES) do
  if type(rex.session[name]) == "function" then functions[#functions+1]="rex.session."..name end
end
if type(rex.match.under) == "function" then functions[#functions+1]="rex.match.under" end
return {functions=functions}
"""

    version: str
    revision: int
    methods: dict[str, Method]
    block_types: dict[str, list[Method]]
    flavors: dict[str, Json]
    block_events: list[Event]
    server_actions: dict[str, Json]
    client_actions: dict[str, Json]
    functions: frozenset[str]

    @classmethod
    def collect(cls, rex: RexCLI, client: str | None) -> Snapshot:
        """Describe the running server and the selected app."""
        api = rex.json("api", "list", "--json")
        server = rex.json("api", "call", "server.version")
        creators = rex.json("block", "types", "--json")["creators"]
        methods = {method["name"]: Method.parse(method) for method in api["methods"]}

        candidates = ",".join(Lua.literal(name.removeprefix("session.")) for name in methods if name.startswith("session."))
        # Any existing session serves as a read-only context.
        scope = ["-s", sessions[0]["session_id"]] if (sessions := rex.json("ls", "--json")["sessions"]) else []
        runtime = rex.json("do", *scope, "-e", cls.PROBE.replace("CANDIDATES", f"{{{candidates}}}"), "--json")

        return cls(
            version=server["rex_version"],
            revision=server.get("api_revision", 0),
            methods=methods,
            block_types={block["creator"]: [Method.parse(method, "args_schema") for method in block.get("methods", [])] for block in api["block_types"]},
            flavors={flavor["flavor"]: flavor.get("options_schema", {"type": "object"}) for creator in creators for flavor in creator.get("flavors", [])},
            block_events=[
                Event(name, "block", schema, creator["name"]) for creator in creators for name, schema in creator.get("api", {}).get("events", {}).items()
            ],
            server_actions={
                action["name"]: action.get("args") or SchemaTypes.closed({})
                for action in rex.json("actions", "--json")["actions"]
                if action.get("kind") != "lua" and not action.get("source")
            },
            client_actions={
                action["name"]: action.get("args") or SchemaTypes.closed({}) for action in rex.json("-C", rex.app(client), "actions", "--json")["actions"]
            },
            functions=frozenset(runtime["functions"]),
        )


@dataclass
class Generator:
    """Render a snapshot as EmmyLua definition files."""

    # Accept names outside the snapshot. They are declared last so exact names win,
    # and take a bare string because an alias would complete every name twice.
    # rex.call has none: it would hide wrong arguments, and Rex fixes the names.
    FALLBACKS = MappingProxyType(
        {
            "rex.bind": Signature("key: string, action: string, args?: table<string, any>"),
            "rex.invoke": Signature("name: string, args?: table<string, any>", "any, string|nil"),
            "rex.client.queue": Signature("name: string, args?: table<string, any>"),
            "rex.block.call": Signature("creator: string, method: string, args?: Rex.DynamicBlockArgs", "any, string|nil"),
            "Rex.RemoteBlock.call": Signature("creator: string, method: string, args: Rex.DynamicRemoteBlockArgs", "any, string|nil"),
            "rex.on": Signature("event: string, callback: fun(ctx: Rex.Context, ev: Rex.DynamicEvent)"),
            "rex.wait": Signature(
                "event: string, filter?: table<string, any>|(fun(ev: Rex.DynamicEvent, ctx: Rex.Context): boolean), timeout?: number",
                'Rex.DynamicEvent|nil, Rex.Context|"timeout"',
            ),
        }
    )

    NAMESPACES = MappingProxyType(
        {
            "Rex": "rex",
            "Rex.Exec": "rex.exec",
            "Rex.UI": "rex.ui",
            "Rex.JSON": "rex.json",
            "Rex.Match": "rex.match",
            "Rex.Profiler": "rex.profile",
        }
    )

    snapshot: Snapshot
    declarations: Declarations = field(default_factory=Declarations, init=False)

    def render(self) -> dict[str, str]:
        """Return each file's content by name.

        Raises:
            ValueError: The API uses a schema or function the types don't model.
        """
        core = TEMPLATE.read_text()

        files = {
            "rex-core.d.lua": TypeFile([*self.file("Global namespaces and the Lua-only API.").lines, core]),
            "rex-call.d.lua": self.methods(),
            "rex-block.d.lua": self.blocks(),
            "rex-session.d.lua": self.sessions(),
            "rex-layout.d.lua": self.layouts(),
            "rex-actions.d.lua": self.actions(),
            "rex-events.d.lua": self.events(),
        }

        for target, fallback in self.FALLBACKS.items():
            self.declarations.signatures[target].append(fallback)

        groups = (
            ("rex-call.d.lua", "Rex.ServerCalls", ["rex.call"]),
            ("rex-actions.d.lua", "Rex.ActionAPI", ["rex.bind", "rex.invoke"]),
            ("rex-actions.d.lua", "Rex.ClientActions", ["rex.client.queue"]),
            ("rex-events.d.lua", "Rex.EventsAPI", ["rex.on", "rex.wait"]),
            ("rex-block.d.lua", "Rex.BlockCalls", ["rex.block.call"]),
            ("rex-block.d.lua", "Rex.RemoteBlock", ["Rex.RemoteBlock.call"]),
            ("rex-session.d.lua", "Rex.SessionHelpers", self.declarations.under("rex.session.")),
            ("rex-session.d.lua", "Rex.RemoteSession", self.declarations.under("Rex.RemoteSession.")),
            ("rex-layout.d.lua", "Rex.LayoutAPI", self.declarations.under("rex.layout.")),
        )

        for filename, name, targets in groups:
            files[filename].lines += ["", self.declarations.api_class(name, targets)]

        if ungrouped := self.declarations.signatures.keys() - {target for _, _, targets in groups for target in targets}:
            raise ValueError(f"Ungrouped API declarations: {', '.join(sorted(ungrouped))}")

        if missing := self.snapshot.functions - {*self.declarations.under("rex."), "rex.exec", "rex.block", *self.template_functions(core)}:
            raise ValueError(f"New runtime functions need declarations in {TEMPLATE.name}: {', '.join(sorted(missing))}")

        return {name: "\n".join(file.lines).rstrip() + "\n" for name, file in files.items()}

    @classmethod
    def template_functions(cls, core: str) -> Iterator[str]:
        """Yield the runtime names of the functions the template declares."""
        namespace = None

        for line in core.splitlines():
            if match := re.match(r"---@class(?:\s+\([^)]*\))?\s+([\w.]+)", line):
                namespace = cls.NAMESPACES.get(match[1])
            elif namespace and (match := re.match(r"---@field (\w+) (?:fun\(|Rex\.(?:\w+\.)?\w+Function\b)", line)):
                yield f"{namespace}.{match[1]}"

    @staticmethod
    def with_layouts(schema: Json) -> Json:
        """Supply the documented recursive input-layout type absent from CLI schemas."""
        schema = deepcopy(schema)
        nodes: list[object] = [schema]

        while nodes:
            if not isinstance(node := nodes.pop(), dict):
                continue

            for name, child in (properties := node.get("properties", {})).items():
                if name == "layout" and isinstance(child, dict) and "object" in (kinds := child.get("type", [])) and not child.get("properties"):
                    child["x-lua-type"] = "Rex.Layout|nil" if "null" in kinds else "Rex.Layout"

            nodes += [*properties.values(), node.get("items"), node.get("additionalProperties")]

        return schema

    def file(self, scope: str) -> TypeFile:
        """Start a file with the shared header."""
        return TypeFile(
            [
                "---@meta",
                "",
                "-- Generated by `just rex-types`; do not edit.",
                f"-- Server: {self.snapshot.version}; API revision {self.snapshot.revision}.",
                f"-- {scope}",
                "-- These are editor definitions, never runtime modules.",
                "",
            ]
        )

    def methods(self) -> TypeFile:
        """Declare rex.call for server methods."""
        file = self.file("Regular server methods and raw block-creator methods.")
        file.lines += [
            "-- Failure returns nil and an error string; missing output schemas use any.",
            "-- Numeric bounds, patterns, and cross-field rules remain runtime checks.",
            "",
        ]
        block_methods = (f"{creator}.{method.name}" for creator, methods in self.snapshot.block_types.items() for method in methods)
        file.alias("Rex.MethodName", [*self.snapshot.methods, *block_methods])

        prefixes: set[str] = set()

        for name, method in sorted(self.snapshot.methods.items()):
            if (prefix := f"Rex.{Lua.pascal(name)}") in prefixes:
                raise ValueError(f"Type name collision for method {name!r}")

            prefixes.add(prefix)
            file.lines += [f"-- {name}", ""]
            args = Args() if method.input is None else file.args(self.with_layouts(method.input), f"{prefix}Args")
            self.declarations.add("rex.call", f"method: {Lua.literal(name)}, {args}", file.returns(method.output, f"{prefix}Result"))

        return file

    def blocks(self) -> TypeFile:
        """Declare rex.call and the block helpers for block methods."""
        file = self.file("Block helpers and raw creator methods; IDs are explicit on remote servers.")
        file.alias("Rex.CreatorName", self.snapshot.block_types)
        file.alias("Rex.BlockMethodName", (method.name for methods in self.snapshot.block_types.values() for method in methods))
        file.lines += [
            "---@alias Rex.DynamicBlockArgs {session_id?: string, block_id?: string}",
            "",
            "---@alias Rex.DynamicRemoteBlockArgs {session_id: string, block_id: string}",
            "",
        ]

        for creator, methods in self.snapshot.block_types.items():
            for method in methods:
                self.block_method(file, creator, method)

        return file

    def block_method(self, file: TypeFile, creator: str, method: Method) -> None:
        """Declare every way to call one block method."""
        prefix = f"Rex.BlockMethods.{Lua.pascal(creator.rpartition('.')[2])}{Lua.pascal(method.name)}"
        schema: Json = {"type": "object"} | (method.input or {})
        required = schema.get("required", [])

        own = file.args(schema, f"{prefix}MethodArgs")
        returns = file.returns(method.output, f"{prefix}Result")

        envelope = SchemaTypes.closed(
            {"session_id": {"type": "string"}, "block_id": {"type": "string"}, "args": {"x-lua-type": own.type_name}},
            required=["session_id", "block_id", *([] if own.optional else ["args"])],
        )
        raw = file.args(envelope, f"{prefix}RawArgs")
        self.declarations.add("rex.call", f"method: {Lua.literal(f'{creator}.{method.name}')}, {raw}", returns)

        properties = schema.get("properties", {}) | {
            "session_id": {"type": "string", "description": "The session containing the block."},
            "block_id": {"type": "string", "description": "The block to call."},
        }

        for target, suffix, ids in (("rex.block.call", "Args", ()), ("Rex.RemoteBlock.call", "RemoteArgs", ("session_id", "block_id"))):
            args = file.args(schema | {"properties": properties, "required": [*required, *ids]}, prefix + suffix)
            self.declarations.add(target, f"creator: {Lua.literal(creator)}, method: {Lua.literal(method.name)}, {args}", returns)

    def sessions(self) -> TypeFile:
        """Declare the session helpers, which default to the current session."""
        file = self.file("Only session helpers verified to exist in the installed Lua runtime.")

        for name, method in sorted(self.snapshot.methods.items()):
            if not name.startswith("session.") or f"rex.{name}" not in self.snapshot.functions:
                continue

            short = name.removeprefix("session.")

            if method.input is None:
                raise ValueError(f"{method.name}: a session helper needs an input schema")

            prefix = f"Rex.{Lua.pascal(method.name)}"
            returns = f"{'any' if method.output is None else Lua.nullable(f'{prefix}Result')}, string|nil"

            schema = self.with_layouts(method.input)
            schema["required"] = [name for name in schema.get("required", []) if name != "session_id"]
            args = file.args(schema, f"Rex.SessionHelpers.{Lua.pascal(short)}Args")

            self.declarations.add(f"rex.session.{short}", str(args), returns, f"{method.description}\nOmitted session_id uses the current context.")

            remote = Args(f"{prefix}Args", optional=not method.input.get("required"))
            self.declarations.add(f"Rex.RemoteSession.{short}", str(remote), returns, method.description)

        return file

    def layouts(self) -> TypeFile:
        """Declare the layout tree and its builders."""
        file = self.file("Documented input layout tree with live flavor-specific creation options.")
        specs: list[str] = []

        for flavor, schema in self.snapshot.flavors.items():
            prefix = f"Rex.Flavors.{Lua.pascal(flavor.removeprefix('com.superlogical.'))}"
            options = file.args(schema, f"{prefix}Options")

            spec = SchemaTypes.closed(
                {"flavor": {"const": flavor}, "options": {"x-lua-type": options.type_name}, "label": {"type": "string"}},
                required=["flavor", *([] if options.optional else ["options"])],
            )
            specs.append(file.schema(spec, f"{prefix}Spec"))

        file.lines += [
            f"---@alias Rex.BlockSpec {Lua.union(specs)}",
            "",
            "---@class (exact) Rex.BlockLayout",
            "---@field block Rex.BlockSpec",
            "",
            "---@class (exact) Rex.SplitLayout",
            "---@field split Rex.SplitSpec",
            "",
            "---@class (exact) Rex.SplitSpec",
            '---@field direction "horizontal"|"vertical"',
            "---@field before Rex.Layout",
            "---@field after Rex.Layout",
            "---@field ratio? number The fraction allocated to before, between zero and one.",
            "",
            "---@alias Rex.Layout Rex.BlockLayout|Rex.SplitLayout",
            "",
        ]

        self.declarations.add("rex.layout.block", "spec: Rex.BlockSpec", "Rex.BlockLayout", "Build one block; no server call is made.")

        for direction in ("horizontal", "vertical"):
            self.declarations.add(
                f"rex.layout.{direction}",
                "ratio: number, before: Rex.Layout, after: Rex.Layout",
                "Rex.SplitLayout",
                "Build a split; ratio is the share given to before.",
            )

        return file

    def actions(self) -> TypeFile:
        """Declare key bindings and the ways to run an action."""
        file = self.file("Bindings, server action invocation, and client action queues.")
        client, server = self.snapshot.client_actions, self.snapshot.server_actions
        # A client action wins on a name collision, matching the keymap's client actions.
        actions = server | client

        file.alias("Rex.ActionName", actions)
        file.alias("Rex.ClientActionName", client)
        file.alias("Rex.ServerActionName", server)

        args = {name: file.args(actions[name], f"Rex.Actions.{Lua.pascal(name)}Args") for name in sorted(actions)}

        for name, parameter in args.items():
            self.declarations.add("rex.bind", f"key: string, action: {Lua.literal(name)}, {parameter}")

        self.declarations.add("rex.bind", "key: string, callback: Rex.KeyHandler")

        for name in client:
            self.declarations.add("rex.client.queue", f"name: {Lua.literal(name)}, {args[name]}")

        for name in server:
            self.declarations.add("rex.invoke", f"name: {Lua.literal(name)}, {args[name]}", "any, string|nil")

        return file

    def events(self) -> TypeFile:
        """Declare events with the payload fields flattened, as Lua receives them."""
        file = self.file("Flattened Lua events; block payload schemas are live, built-in events are documented supplements.")
        registrations: list[tuple[str, str, str]] = []
        block_events: list[str] = []

        if (clients := self.snapshot.methods["client.list"].output) is None:
            raise ValueError("client.list: events need its output schema")

        for event in (*Event.builtin(clients["properties"]["clients"]["items"]), *self.snapshot.block_events):
            name = f"Rex.Events.{Lua.pascal(event.short_name)}"
            converter = SchemaTypes(event.schema, f"{name}Payload")
            payload = converter.type_for(event.schema)
            file.lines += converter.lines

            is_block = event.scope == "block"
            file.lines += [
                f"---@class {name}: {'Rex.BlockEvent' if is_block else 'Rex.Event'}<{payload}>",
                f"---@field type {Lua.literal('block_event' if is_block else event.name)}",
            ]

            if event.scope != "server":
                file.lines.append("---@field session_id string")

            if is_block:
                file.lines += [f"---@field creator_name {Lua.literal(event.creator)}", f"---@field name {Lua.literal(event.name)}"]
                block_events.append(name)

            required = event.schema.get("required", [])
            file.lines += [
                *(
                    Lua.field(key, converter.type_for(child), SchemaTypes.describe(child), optional=key not in required)
                    for key, child in event.schema.get("properties", {}).items()
                ),
                "",
            ]
            registrations += [(registered, name, Event.CONTEXTS[event.scope]) for registered in event.names]

        file.lines += [f"---@alias Rex.AnyBlockEvent {Lua.union(block_events)}", ""]
        registrations.append(("block_event", "Rex.AnyBlockEvent", "Rex.BlockContext"))
        file.alias("Rex.EventName", (registered for registered, _, _ in registrations))

        for registered, name, context in registrations:
            self.declarations.add("rex.on", f"event: {Lua.literal(registered)}, callback: fun(ctx: {context}, ev: {name})")
            self.declarations.add(
                "rex.wait",
                f"event: {Lua.literal(registered)}, filter?: table<string, any>|(fun(ev: {name}, ctx: {context}): boolean), timeout?: number",
                f'{name}|nil, {context}|"timeout"',
            )

        return file


app = typer.Typer(add_completion=False)


@app.command(help=__doc__)
def main(
    rex: Annotated[str, typer.Option(metavar="BINARY", help="Rex executable")] = "rex",
    client: Annotated[str | None, typer.Option(help="App ID or exact label when several apps are connected")] = None,
) -> None:
    try:
        snapshot = Snapshot.collect(RexCLI(rex), client)
        # Render everything before replacing any files.
        files = Generator(snapshot).render()
        TYPES.mkdir(exist_ok=True)

        for name, content in files.items():
            (TYPES / name).write_text(content)
    except subprocess.CalledProcessError as error:
        err.print((error.stderr or str(error)).strip())
        raise typer.Exit(1) from error
    except (OSError, TypeError, ValueError, KeyError, subprocess.TimeoutExpired) as error:
        err.print(f"Generation failed: {error}")
        raise typer.Exit(1) from error

    out.print(
        f"Generated {len(files)} Rex definition files: {len(snapshot.methods)} server methods, "
        f"{sum(map(len, snapshot.block_types.values()))} block methods, "
        f"{len(snapshot.client_actions)} client actions"
    )


if __name__ == "__main__":
    app()
