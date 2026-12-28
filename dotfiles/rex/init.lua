require("scratch")
require("tabs")

local terminal = "com.superlogical.terminal"
local shell = "com.superlogical.terminal.shell"

-- rex.bind replaces anything already on the key, Rex's defaults included.

-- cmd+r renames the session instead of refreshing it.
rex.bind("cmd+r", "session.rename")
rex.bind("shift+cmd+r", "client.tab.rename")

---@param ctx Rex.Context
local function focused_pwd(ctx)
    local ok, res = pcall(rex.block.call, terminal, "pwd", { block_id = ctx.block_id })

    if not ok or not res or not res.pwd then
        return nil
    end

    local path = res.pwd:match("^file://[^/]*(/.*)$") or res.pwd

    return (path:gsub("%%(%x%x)", function(hex)
        return string.char(tonumber(hex, 16) or 0)
    end))
end

---@param ctx Rex.Context
---@param command string[]
---@param bounds number[]?
local function float(ctx, command, bounds)
    local _, err = rex.session.new_layer({
        bounds = bounds or { 0.05, 0.05, 0.9, 0.9 },
        -- bounds = bounds or { 0, 0, 1, 1 },
        focus = true,
        layout = rex.layout.block({
            flavor = shell,
            options = { command = command, cwd = focused_pwd(ctx) },
        }),
    })
    if err ~= nil then
        error(err, 0)
    end
end

-- Lazygit in a floating pane, in the focused pane's directory.
rex.action({
    name = "gitui_float",
    title = "Open GitUI in Floating Pane",
    keywords = "git",
    run = function(ctx, _args)
        float(ctx, { "gitui" })
    end,
})

rex.bind("ctrl+cmd+g", "gitui_float")

-- Neovim reports `nvim -c "RexResume <name>"` itself (~/.config/nvim/plugin/rex-resume.lua);
-- rex.match.id keeps the name to a resession session file name, never a path.
rex.set("resume.trust.nvim", {
    command = { "nvim", "-c", rex.match.id({ prefix = "RexResume " }) },
})

-- require("projects").setup({
--     key = "alt+cmd+n", -- false to bind nothing
--     worktrees = "~/.rex/worktrees", -- where new worktrees are made
--     roots = { "~/Code" }, -- folders whose repositories are listed without being added
-- })
