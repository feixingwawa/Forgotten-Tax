local cjson = require("cjson")
local SaveGame = {}

function SaveGame.Snapshot(store, bus, context)
    return {
        meta = { schema_version = "1.1.0", canon_revision = "R1" },
        runtime = {
            state = store:Snapshot(),
            events = bus:Snapshot(),
            context = context or {},
        },
    }
end

function SaveGame.Encode(snapshot)
    return cjson.encode(snapshot)
end

function SaveGame.Decode(encoded)
    assert(type(encoded) == "string", "SaveGame.Decode requires encoded string")
    return cjson.decode(encoded)
end

return SaveGame
