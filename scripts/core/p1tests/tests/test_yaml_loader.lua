local T = require("core.tests.minitest_p1")
local ContractLoader = require("core.contract_loader")
local StateStore = require("core.state_store")
local contract = ContractLoader.LoadAll(".").contract

T.describe("yaml_loader", function()
    T.it("契约真源副本可被加载", function()
        T.assert_true(contract.states["chapter.ch00.first_case_outcome"] ~= nil)
        T.assert_eq(contract.states["chapter.ch00.first_case_outcome"].scope, "campaign")
    end)
    T.it("未注册状态不在契约集中", function()
        T.assert_eq(contract.states["local.ch01.commitments"], nil)
    end)
end)
return true
