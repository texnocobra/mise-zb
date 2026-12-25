local cmd = require("cmd")

function PLUGIN:PackageInstall(ctx)
    local names = {}
    for _, pkg in ipairs(ctx.packages) do
        if not pkg.name:match("^[%w@+._/-]+$") then
            error("invalid zb formula name: " .. pkg.name)
        end
        table.insert(names, pkg.name)
    end
    local list = table.concat(names, " ")

    if ctx.dry_run then
        if ctx.update then
            print("would run: zb update")
        end
        print("would run: zb install " .. list)
        return
    end
    -- `--update` asks to refresh the manager's metadata first; for zb that is its formula index.
    if ctx.update then
        cmd.exec("zb update")
    end
    -- Unquoted on purpose: the shell splits the validated names into separate arguments, one zb call for the batch.
    -- A failed zb raises a Lua error with its stderr, which fails the batch.
    cmd.exec("zb install $ZB_FORMULAS", { env = { ZB_FORMULAS = list } })
end
