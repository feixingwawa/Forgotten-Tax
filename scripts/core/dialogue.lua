local DialogueRunner = {}
DialogueRunner.__index = DialogueRunner

local function clone(value, seen)
    if type(value) ~= "table" then return value end
    seen = seen or {}
    if seen[value] then return seen[value] end
    local copy = {}
    seen[value] = copy
    for key, item in pairs(value) do
        copy[clone(key, seen)] = clone(item, seen)
    end
    return copy
end

local function contains(values, expected)
    for _, value in ipairs(values or {}) do
        if value == expected then return true end
    end
    return false
end

local function stanceForTrust(value)
    if value <= -2 then return "HOSTILE" end
    if value == -1 then return "GUARDED" end
    if value == 0 then return "NEUTRAL" end
    if value == 1 then return "TRUSTING" end
    return "ALLIED"
end

function DialogueRunner.new(store, bus, evaluator, contentGraph)
    assert(store and bus and evaluator, "DialogueRunner requires store, bus and evaluator")
    assert(type(contentGraph) == "table" and type(contentGraph.nodes) == "table", "DialogueRunner requires graph nodes")
    return setmetatable({
        store = store,
        bus = bus,
        evaluator = evaluator,
        graph = contentGraph,
        nodeId = nil,
        finished = false,
        commitments = {},
        trust = {},
    }, DialogueRunner)
end

function DialogueRunner:_ensureLocalState()
    local ok, statements = pcall(function() return self.store:get("local.ch01.statements") end)
    if not ok or type(statements) ~= "table" then
        self.store:set("local.ch01.statements", {})
    end
end

function DialogueRunner:_node(nodeId)
    local node = self.graph.nodes[nodeId]
    assert(node, "Unknown dialogue node: " .. tostring(nodeId))
    return node
end

function DialogueRunner:_emitAll(events, payload)
    for _, eventName in ipairs(events or {}) do
        self.bus:emit(eventName, payload, self.graph.checkpointId .. ":" .. self.nodeId)
    end
end

function DialogueRunner:_applyStatement(statementId, checkpointId)
    if not statementId then return end
    local committed = self.commitments[checkpointId]
    assert(committed == nil or committed == statementId,
        "First statement commitment cannot be overwritten at checkpoint " .. checkpointId)
    if not committed then
        self.commitments[checkpointId] = statementId
    end

    local statements = self.store:get("local.ch01.statements")
    if type(statements) ~= "table" then statements = {} end
    if not contains(statements, statementId) then
        table.insert(statements, statementId)
        self.store:set("local.ch01.statements", statements)
    end
end

function DialogueRunner:_applyTrust(delta)
    if not delta then return end
    assert(type(delta.character) == "string" and delta.character ~= "", "trustDelta requires character")
    assert(type(delta.value) == "number" and delta.value % 1 == 0, "trustDelta requires integer value")
    self.trust[delta.character] = (self.trust[delta.character] or 0) + delta.value
end

function DialogueRunner:start()
    self:_ensureLocalState()
    self.nodeId = self.graph.start or "start"
    self.finished = false
    return self:current()
end

function DialogueRunner:current()
    if self.finished or not self.nodeId then return nil end
    local node = self:_node(self.nodeId)
    return clone(node)
end

function DialogueRunner:_available(option)
    if not option.conditions then return true end
    return self.evaluator:eval(option.conditions)
end

function DialogueRunner:questionChoices()
    local node = self:_node(self.nodeId)
    assert(node.type == "question", "Current dialogue node is not a question")
    local choices = {}
    for index, nodeId in ipairs(node.answerNodes or {}) do
        local answer = self:_node(nodeId)
        local option = answer.options and answer.options[1] or {}
        choices[index] = {
            index = index,
            nodeId = nodeId,
            speaker = answer.speaker or "未知证词人",
            text = option.text or "继续询问",
            available = self:_available(option),
        }
    end
    return choices
end

function DialogueRunner:choose(optionIndex)
    assert(not self.finished and self.nodeId, "Dialogue has not started or is finished")
    local node = self:_node(self.nodeId)
    assert(type(optionIndex) == "number", "Dialogue option index must be a number")

    if node.type == "question" then
        local nodeId = node.answerNodes[optionIndex]
        assert(nodeId, "Question answer index does not exist")
        self.nodeId = nodeId
        return self:current()
    end

    assert(node.type == "choice", "Current dialogue node is not selectable")
    local option = node.options[optionIndex]
    assert(option, "Choice option index does not exist")
    assert(self:_available(option), "Choice option conditions are not satisfied")

    self:_applyStatement(option.statementId, option.checkpointId or node.checkpointId or self.graph.checkpointId)
    self:_applyTrust(option.trustDelta)
    self:_emitAll(option.events, {
        graphId = self.graph.id,
        nodeId = self.nodeId,
        statementId = option.statementId,
    })
    self.nodeId = option.next
    assert(self.nodeId, "Choice option requires next node")
    return self:current()
end

function DialogueRunner:advance()
    assert(not self.finished and self.nodeId, "Dialogue has not started or is finished")
    local node = self:_node(self.nodeId)
    -- FR-14 cine 节点在 advance() 语义上等同于 line：调用 advance() = 表示这一段已看完/已跳过，推进到下一个节点。
    -- 这样"人工跳过运镜" = 手动 AdvanceDialogue = 调用 advance()；
    -- "自然播完运镜" = 表现层在进度满时调用 AdvanceDialogue = 调 advance()。两条路径完全一致，NFR-13 有状态零差。
    local accepted = node.type == "line" or node.type == "cine"
    assert(accepted, "Only line/cine nodes can advance; current=" .. tostring(node.type))
    if node.type == "cine" then
        -- PRD：单段 ≤ 20s，超限构建期应拦截；这里只 print 警告，不改变状态。
        local dur = tonumber(node.totalSeconds) or 0
        if dur <= 0 or dur > 20 then
            print("[dialogue-cine] WARN totalSeconds invalid (node=" .. self.nodeId .. ", raw=" .. tostring(dur) .. "); capped to 20s by UI layer")
        end
    end
    if node.next then
        self.nodeId = node.next
        return self:current()
    end
    self.finished = true
    self:_emitAll(self.graph.completionEvents, { graphId = self.graph.id })
    return nil
end

function DialogueRunner:isFinished()
    return self.finished
end

function DialogueRunner:commitTrust(committer, outcome)
    assert(committer and committer.commit, "DialogueRunner requires OutcomeCommitter")
    assert(type(outcome) == "table" and outcome.chapter == "CH01" and type(outcome.campaign_writes) == "table",
        "Dialogue trust can only commit a CH01 outcome")
    outcome.campaign_writes["relationship.wen_xu.stance"] = stanceForTrust(self.trust.he or 0)
    outcome.campaign_writes["relationship.zhou_yuan.stance"] = stanceForTrust(self.trust.zhou or 0)
    return committer:commit(outcome)
end

function DialogueRunner:snapshot()
    return {
        commitments = clone(self.commitments),
        trust = clone(self.trust),
        nodeId = self.nodeId,
        finished = self.finished,
    }
end

function DialogueRunner:restore(snapshot)
    assert(type(snapshot) == "table" and type(snapshot.commitments) == "table" and type(snapshot.trust) == "table",
        "Invalid DialogueRunner snapshot")
    self.commitments = clone(snapshot.commitments)
    self.trust = clone(snapshot.trust)
    self.nodeId = snapshot.nodeId
    self.finished = snapshot.finished == true
end

function DialogueRunner.New(store, bus, evaluator, contentGraph)
    return DialogueRunner.new(store, bus, evaluator, contentGraph)
end

return DialogueRunner
