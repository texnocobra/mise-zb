local cmd = require("cmd")

function PLUGIN:PackageInstalled(ctx)
    -- `zb list` prints "<name> <version>" per line; "No formulas installed." has three words and never matches.
    local installed = {}
    for line in cmd.exec("zb list"):gmatch("[^\r\n]+") do
        local name, version = line:match("^(%S+) (%S+)$")
        if name then
            installed[name] = version
        end
    end

    local results = {}
    for _, pkg in ipairs(ctx.packages) do
        -- It is unknown whether zb lists a tap formula as "user/tap/formula" or "formula": try both.
        local version = installed[pkg.name] or installed[pkg.name:match("[^/]+$")]
        table.insert(results, {
            name = pkg.name,
            state = version and "installed" or "missing",
            version = version,
        })
    end
    return { packages = results }
end
