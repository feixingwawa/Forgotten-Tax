local Yaml = {}

local function fail(lineNumber, message)
    error("YAML line " .. tostring(lineNumber) .. ": " .. message)
end

local function trim(value)
    return value:match("^%s*(.-)%s*$")
end

local function stripComment(text, lineNumber)
    local quote = nil
    local escaped = false
    for index = 1, #text do
        local char = text:sub(index, index)
        if quote then
            if escaped then
                escaped = false
            elseif quote == '"' and char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
        elseif char == '"' or char == "'" then
            quote = char
        elseif char == "#" then
            return trim(text:sub(1, index - 1))
        end
    end
    if quote then
        fail(lineNumber, "unclosed quoted string")
    end
    return trim(text)
end

local function splitInline(text, separator, lineNumber)
    local result = {}
    local quote = nil
    local escaped = false
    local startIndex = 1
    for index = 1, #text do
        local char = text:sub(index, index)
        if quote then
            if escaped then
                escaped = false
            elseif quote == '"' and char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
        elseif char == '"' or char == "'" then
            quote = char
        elseif char == separator then
            table.insert(result, trim(text:sub(startIndex, index - 1)))
            startIndex = index + 1
        end
    end
    if quote then
        fail(lineNumber, "unclosed quoted string")
    end
    table.insert(result, trim(text:sub(startIndex)))
    return result
end

local function findSeparator(text, lineNumber)
    local quote = nil
    local escaped = false
    for index = 1, #text do
        local char = text:sub(index, index)
        if quote then
            if escaped then
                escaped = false
            elseif quote == '"' and char == "\\" then
                escaped = true
            elseif char == quote then
                quote = nil
            end
        elseif char == '"' or char == "'" then
            quote = char
        elseif char == ":" then
            return index
        end
    end
    if quote then
        fail(lineNumber, "unclosed quoted string")
    end
    return nil
end

local parseScalar

local function parseInlineMap(text, lineNumber)
    local map = {}
    local body = trim(text:sub(2, -2))
    if body == "" then
        return map
    end
    for _, item in ipairs(splitInline(body, ",", lineNumber)) do
        local separator = findSeparator(item, lineNumber)
        if not separator then
            fail(lineNumber, "inline map entry requires ':'")
        end
        local key = trim(item:sub(1, separator - 1))
        if key == "" then
            fail(lineNumber, "inline map key cannot be empty")
        end
        map[key] = parseScalar(trim(item:sub(separator + 1)), lineNumber)
    end
    return map
end

parseScalar = function(text, lineNumber)
    text = trim(text)
    if text == "" or text == "null" or text == "~" then
        return nil
    elseif text == "true" then
        return true
    elseif text == "false" then
        return false
    elseif text:match("^[+-]?%d+$") then
        return tonumber(text)
    elseif text:sub(1, 1) == '"' then
        if #text < 2 or text:sub(-1) ~= '"' then
            fail(lineNumber, "unclosed double-quoted string")
        end
        local value = text:sub(2, -2)
        return (value:gsub('\\"', '"'):gsub('\\n', '\n'):gsub('\\\\', '\\'))
    elseif text:sub(1, 1) == "'" then
        if #text < 2 or text:sub(-1) ~= "'" then
            fail(lineNumber, "unclosed single-quoted string")
        end
        return text:sub(2, -2):gsub("''", "'")
    elseif text:sub(1, 1) == "[" then
        if text:sub(-1) ~= "]" then
            fail(lineNumber, "unclosed inline list")
        end
        local list = {}
        local body = trim(text:sub(2, -2))
        if body ~= "" then
            for _, item in ipairs(splitInline(body, ",", lineNumber)) do
                table.insert(list, parseScalar(item, lineNumber))
            end
        end
        return list
    elseif text:sub(1, 1) == "{" then
        if text:sub(-1) ~= "}" then
            fail(lineNumber, "unclosed inline map")
        end
        return parseInlineMap(text, lineNumber)
    end
    return text
end

local function parseKeyValue(text, lineNumber)
    local separator = findSeparator(text, lineNumber)
    if not separator then
        fail(lineNumber, "map entry requires ':'")
    end
    local key = trim(text:sub(1, separator - 1))
    if key == "" then
        fail(lineNumber, "map key cannot be empty")
    end
    return key, trim(text:sub(separator + 1))
end

function Yaml.parse(text)
    assert(type(text) == "string", "yaml.parse requires text")
    local tokens = {}
    local lineNumber = 0
    for rawLine in (text .. "\n"):gmatch("(.-)\n") do
        lineNumber = lineNumber + 1
        if rawLine:find("\t", 1, true) then
            fail(lineNumber, "tabs are not supported")
        end
        local spaces, body = rawLine:match("^( *)(.*)$")
        body = stripComment(body, lineNumber)
        if body ~= "" and body ~= "---" then
            if #spaces % 2 ~= 0 then
                fail(lineNumber, "indentation must use multiples of two spaces")
            end
            table.insert(tokens, { indent = #spaces, text = body, line = lineNumber })
        end
    end
    if #tokens == 0 then
        return {}
    end
    if tokens[1].indent ~= 0 then
        fail(tokens[1].line, "root must start at indentation zero")
    end

    local function parseBlock(index, indent, seed)
        local first = tokens[index]
        if not first or first.indent < indent then
            return seed or {}, index
        end
        if first.indent > indent then
            fail(first.line, "unexpected nested indentation")
        end
        local isList = first.text == "-" or first.text:sub(1, 2) == "- "
        local output = seed or {}
        while index <= #tokens do
            local token = tokens[index]
            if token.indent < indent then
                break
            end
            if token.indent > indent then
                fail(token.line, "unexpected nested indentation")
            end
            local itemIsList = token.text == "-" or token.text:sub(1, 2) == "- "
            if itemIsList ~= isList then
                fail(token.line, "cannot mix map and list entries")
            end
            if isList then
                local itemText = trim(token.text:sub(2))
                if itemText == "" then
                    local child = tokens[index + 1]
                    if not child or child.indent ~= indent + 2 then
                        fail(token.line, "list item requires nested value")
                    end
                    local value
                    value, index = parseBlock(index + 1, indent + 2)
                    table.insert(output, value)
                else
                    local separator = findSeparator(itemText, token.line)
                    if separator then
                        local item = {}
                        local key, valueText = parseKeyValue(itemText, token.line)
                        index = index + 1
                        if valueText == "" then
                            local child = tokens[index]
                            if not child or child.indent <= indent then
                                fail(token.line, "map key requires nested value")
                            end
                            item[key], index = parseBlock(index, child.indent)
                        else
                            item[key] = parseScalar(valueText, token.line)
                        end
                        local childIndent = tokens[index] and tokens[index].indent
                        if childIndent and childIndent > indent then
                            item, index = parseBlock(index, childIndent, item)
                        end
                        table.insert(output, item)
                    else
                        table.insert(output, parseScalar(itemText, token.line))
                        index = index + 1
                    end
                end
            else
                local key, valueText = parseKeyValue(token.text, token.line)
                index = index + 1
                if valueText == "" then
                    local child = tokens[index]
                    if not child or child.indent ~= indent + 2 then
                        fail(token.line, "map key requires nested value")
                    end
                    output[key], index = parseBlock(index, indent + 2)
                else
                    output[key] = parseScalar(valueText, token.line)
                end
            end
        end
        return output, index
    end

    local result, nextIndex = parseBlock(1, 0)
    if nextIndex <= #tokens then
        fail(tokens[nextIndex].line, "unparsed YAML content")
    end
    return result
end

function Yaml.parseFile(file)
    assert(file and file.IsOpen and file:IsOpen(), "yaml.parseFile requires an open File")
    return Yaml.parse(file:ReadString())
end

return Yaml
