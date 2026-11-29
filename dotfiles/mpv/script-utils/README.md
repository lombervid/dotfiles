# Script Modules

To use a module in a script add:
```lua
local modules_dir = mp.command_native({ "expand-path", "~~/script-utils" })
package.path = modules_dir .. "/?.lua;" .. package.path
```

And then require the desired module:
```lua
local utils = require("utils")

local my_var = true
utils.print_var(my_var)
```
