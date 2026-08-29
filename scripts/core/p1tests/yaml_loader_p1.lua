local YamlLoader = {}

local function trim(value) return value:match("^%s*(.-)%s*$") end

local function stripComment(value)
    local quote
    for index = 1, #value do
        local c = value:sub(index, index)
        if quote then
            if c == quote then quote = nil end
        elseif c == '"' or c == "'" then quote = c
        elseif c == "#" then return trim(value:sub(1, index - 1)) end
    end
    return trim(value)
end

local function split(value, separator)
    local result, startIndex, quote = {}, 1, nil
    for index = 1, #value do
        local c = value:sub(index, index)
        if quote then
            if c == quote then quote = nil end
        elseif c == '"' or c == "'" then quote = c
        elseif c == separator then
            table.insert(result, trim(value:sub(startIndex, index - 1)))
            startIndex = index + 1
        end
    end
    table.insert(result, trim(value:sub(startIndex)))
    return result
end

local function scalar(value)
    value = trim(value)
    if value == "" or value == "null" or value == "~" then return nil end
    if value == "true" then return true end
    if value == "false" then return false end
    if value:match("^[+-]?%d+$") then return tonumber(value) end
    if value:sub(1, 1) == '"' and value:sub(-1) == '"' then
        return value:sub(2, -2):gsub('\\"', '"'):gsub('\\n', '\n')
    end
    if value:sub(1, 1) == "'" and value:sub(-1) == "'" then
        return value:sub(2, -2):gsub("''", "'")
    end
    if value:sub(1, 1) == "[" and value:sub(-1) == "]" then
        local result, body = {}, trim(value:sub(2, -2))
        if body ~= "" then for _, item in ipairs(split(body, ",")) do result[#result + 1] = scalar(item) end end
        return result
    end
    if value:sub(1, 1) == "{" and value:sub(-1) == "}" then
        local result, body = {}, trim(value:sub(2, -2))
        if body ~= "" then
            for _, item in ipairs(split(body, ",")) do
                local key, itemValue = item:match("^%s*([^:]+):%s*(.-)%s*$")
                if key then result[trim(key)] = scalar(itemValue) end
            end
        end
        return result
    end
    return value
end

local function parse(text)
    local tokens, line = {}, 0
    for raw in (text .. "\n"):gmatch("(.-)\n") do
        line = line + 1
        local spaces, body = raw:match("^( *)(.*)$")
        body = stripComment(body)
        if body ~= "" and body ~= "---" then
            if raw:find("\t", 1, true) then error("YAML line " .. line .. ": tabs are unsupported") end
            if #spaces % 2 ~= 0 then error("YAML line " .. line .. ": indentation must use two spaces") end
            tokens[#tokens + 1] = { indent = #spaces, text = body, line = line }
        end
    end

    local function block(index, indent, seed)
        local first = tokens[index]
        if not first or first.indent < indent then return seed or {}, index end
        if first.indent ~= indent then error("YAML line " .. first.line .. ": unexpected indentation") end
        local list = first.text == "-" or first.text:sub(1, 2) == "- "
        local out = seed or {}
        while index <= #tokens do
            local token = tokens[index]
            if token.indent < indent then break end
            if token.indent > indent then error("YAML line " .. token.line .. ": unexpected indentation") end
            local isList = token.text == "-" or token.text:sub(1, 2) == "- "
            if isList ~= list then error("YAML line " .. token.line .. ": mixed map/list") end
            if list then
                local itemText = trim(token.text:sub(2))
                if itemText == "" then
                    out[#out + 1], index = block(index + 1, indent + 2)
                else
                    local key, valueText = itemText:match("^%s*([^:]+):%s*(.-)%s*$")
                    if key then
                        local item = { [trim(key)] = scalar(valueText) }
                        index = index + 1
                        if tokens[index] and tokens[index].indent == indent + 2 then item, index = block(index, indent + 2, item) end
                        out[#out + 1] = item
                    else
                        out[#out + 1] = scalar(itemText)
                        index = index + 1
                    end
                end
            else
                local key, valueText = token.text:match("^%s*([^:]+):%s*(.-)%s*$")
                if not key then error("YAML line " .. token.line .. ": map entry requires ':'") end
                index = index + 1
                if valueText == "" then out[trim(key)], index = block(index, indent + 2) else out[trim(key)] = scalar(valueText) end
            end
        end
        return out, index
    end
    return block(1, 0)
end

local function readText(path)
    if cache and cache.GetFile then
        local file = cache:GetFile(path)
        if file and file:IsOpen() then
            local text = file:ReadString()
            file:Close()
            return text
        end
    end
    if io and io.open then
        local ok, file = pcall(io.open, path, "r")
        if ok and file then local text = file:read("*a"); file:close(); return text end
    end
    if File then
        local file = File(path, FILE_READ)
        if file and file:IsOpen() then local text = file:ReadString(); file:Close(); return text end
    end
    return nil
end

function YamlLoader.Load(absPath)
    local text = readText(absPath)
    if not text then return { ok = false, err = "file not found: " .. tostring(absPath) } end
    local ok, data = pcall(parse, text)
    if not ok then return { ok = false, err = tostring(data) } end
    return { ok = true, data = data }
end

return YamlLoader
