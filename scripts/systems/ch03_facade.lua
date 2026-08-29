-- CH03 流程顺序：
-- Start → C00 ContactFirstPerson → C01 ReviewOldTaxRecords → C02 RecognizeIdentity
-- → C03 NegotiateReturnPolicy → C05 AssignStopAuthority → C06 CloseCohabitationSession
-- → COMPLETE WrapUp
-- 每个方法只允许在对应 runner.node 调用，越界由 assert 拦截。

local CH03InputReader = require("systems.ch03_input_reader")
local CH03 = require("systems.ch03_runner")

local Facade = {}
Facade.__index = Facade

function Facade.New(store, bus)
    local inputReader = CH03InputReader.New(store)
    inputReader:ValidateContractInputs()
    local runner = CH03.New(store, bus, inputReader)
    runner:Start()
    return setmetatable({ store = store, bus = bus, inputReader = inputReader, runner = runner }, Facade)
end

function Facade:_assertNode(expected)
    assert(self.runner:State().node == expected, expected .. " required")
end

function Facade:State()
    return self.runner:State()
end

function Facade:Start()
    self:_assertNode("C00")
    return self.runner:Start()
end

function Facade:ContactFirstPerson(person)
    self:_assertNode("C00")
    return self.runner:ContactFirstPerson(person)
end

function Facade:ReviewOldTaxRecords()
    self:_assertNode("C01")
    return self.runner:ReviewOldTaxRecords()
end

function Facade:RecognizeIdentity(recognition)
    self:_assertNode("C02")
    return self.runner:RecognizeIdentity(recognition)
end

function Facade:NegotiateReturnPolicy(policy, consentMode)
    self:_assertNode("C03")
    return self.runner:NegotiateReturnPolicy(policy, consentMode)
end

function Facade:AssignStopAuthority(authority)
    self:_assertNode("C04")
    return self.runner:AssignStopAuthority(authority)
end

function Facade:CloseCohabitationSession()
    self:_assertNode("C06")
    return self.runner:CloseCohabitationSession()
end

function Facade:WrapUp()
    self:_assertNode("COMPLETE")
    return self.runner:WrapUp()
end

return Facade
