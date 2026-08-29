local T = require("core.tests.minitest_p1")
local CH03InputReader = require("systems.ch03_input_reader")

local store = {
    values = {
        ["chapter.ch02.decree"] = "PUBLIC_EVIDENCE",
        ["chapter.ch02.record_custodian"] = "LUOFEI",
        ["chapter.ch01.carried_evidence"] = { "BELL" },
        ["relationship.wen_xu.stance"] = "GUARDED",
        ["relationship.luo_fei.stance"] = "TRUSTING",
        ["memory.debts"] = {
            { source = "CH02", erased_detail = "NAMELESS", chapter = "ch02" },
        },
    },
    Get = function(self, key)
        return { ok = true, value = self.values[key] }
    end,
}

T.describe("CH03 input reader smoke", function()
    T.it("读取契约输入并隔离快照引用", function()
        local reader = CH03InputReader.New(store)
        T.assert_true(reader:ValidateContractInputs())
        local snapshot = reader:GetInput()
        local entry = reader:DeriveCH03EntryMode()

        T.assert_eq(snapshot.decree, "PUBLIC_EVIDENCE")
        T.assert_eq(snapshot.record_custodian, "LUOFEI")
        T.assert_eq(entry.first_contact, "ARCHIVE")

        snapshot.carried_evidence[1] = "MUTATED"
        snapshot.ch02_debts[1].erased_detail = "MUTATED"
        T.assert_eq(store.values["chapter.ch01.carried_evidence"][1], "BELL")
        T.assert_eq(store.values["memory.debts"][1].erased_detail, "NAMELESS")
    end)
end)

return true
