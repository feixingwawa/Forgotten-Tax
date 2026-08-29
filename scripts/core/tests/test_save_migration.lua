local T = require("core.tests.minitest_p1")
local SaveMigration = require("core.save_migration")
local SaveGame = require("core.save_game")

T.describe("save_migration", function()
    T.it("R0 旧键迁移到 R1", function()
        local old = {
            schema_version = "1.0.0",
            canon_revision = "R0",
            states = {
                CH02_DECREE = "PUBLIC_SCOPE",
                RECORD_CUSTODIAN = "CENYAO",
                SLEEP_DEBT = 1,
            },
        }
        local result = SaveMigration.Migrate(old)
        T.assert_true(result.ok)
        T.assert_eq(result.save.meta.schema_version, "1.1.0")
        T.assert_eq(result.save.meta.canon_revision, "R1")
        T.assert_eq(result.save.states["chapter.ch02.decree"], "PUBLIC_SCOPE")
        T.assert_eq(result.save.states["chapter.ch02.record_custodian"], "CENYAO")
    end)
    T.it("缺失字段补默认值", function()
        local result = SaveMigration.Migrate({ schema_version = "1.1.0", canon_revision = "R1", states = {} })
        T.assert_true(result.ok)
        T.assert_true(type(result.save.states["progress.completed_chapters"]) == "table")
        T.assert_eq(result.save.meta.schema_version, "1.1.0")
    end)
    T.it("未知 schema 拒绝迁移", function()
        local result = SaveMigration.Migrate({ schema_version = "9.9.9", states = {} })
        T.assert_eq(result.ok, false)
        T.assert_eq(result.err.code, "UNSUPPORTED_SAVE_SCHEMA")
    end)
end)

T.describe("save_game", function()
    T.it("保存并恢复运行时状态", function()
        local store = { Snapshot = function() return { a = 1 } end, Restore = function(_, snapshot) return snapshot.a == 1 end }
        local bus = { Snapshot = function() return { events = { "x" } } end, Restore = function() end }
        local snapshot = SaveGame.Snapshot(store, bus, { chapter = "CH01" })
        local encoded = SaveGame.Encode(snapshot)
        local decoded = SaveGame.Decode(encoded)
        T.assert_eq(decoded.runtime.state.a, 1)
        T.assert_eq(decoded.runtime.context.chapter, "CH01")
    end)
end)
return true
