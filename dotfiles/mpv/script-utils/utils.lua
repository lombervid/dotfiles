local msg = require("mp.msg")
local Module = {}

msg.info("Loading `utils.lua` module")

local function print_table(var, prefix)
    local indentation = prefix or ""
    for i, value in pairs(var) do
        if type(value) ~= "table" then
            msg.info(string.format("%s[%s] (%s) => \"%s\"", indentation, i, type(value), value))
        else
            msg.info(string.format("%s[%s] (table) =>", indentation, i))
            print_table(value, indentation .. "  ")
        end
    end
end

function Module.print_var(var)
    if type(var) ~= "table" then
        msg.info(string.format("(%s) => \"%s\""), type(var))
    else
        msg.info("(table) =>")
        print_table(var, "  ")
    end
end

return Module
