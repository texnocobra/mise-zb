local cmd = require("cmd")

-- mise passes only packages it installed itself and that no config declares any more.
function PLUGIN:PackageUninstall(ctx)
    local names = {}
    for _, pkg in ipairs(ctx.packages) do
        if not pkg.name:match("^[%w@+._/-]+$") then
            error("invalid zb formula name: " .. pkg.name)
        end
        table.insert(names, pkg.name)
    end
    -- Unquoted on purpose: the shell splits the validated names into separate arguments.
    cmd.exec("zb uninstall $ZB_FORMULAS", { env = { ZB_FORMULAS = table.concat(names, " ") } })
end
