--[[
	PRISM sandboxed interpreter (SERVER ONLY).

	Threat model:
	- Player-authored source must never reach loadstring / CompileString / RunString.
	- Only an explicit host API table is callable.
	- Hard caps on instructions, depth, strings, output, and wall time.
	- Rate-limited per SteamID session.
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.prism = ix.cs.prism or {}

-- Never leave this nil: sv_prism can load/refresh before sh_prism (or after a bad refresh).
-- Call SyncLimits() at entry points so live ix.cs.prism.LIMITS is picked up.
local LIMITS = ix.cs.prism.LIMITS or {}

local function SyncLimits()
	if (istable(ix.cs.prism) and istable(ix.cs.prism.LIMITS)) then
		LIMITS = ix.cs.prism.LIMITS
	elseif (!istable(LIMITS)) then
		LIMITS = {}
	end

	return LIMITS
end

local rateBuckets = {} -- [steamid] = { lastRun, windowStart, windowCount, lastTick, tickWindowStart, tickCount }
local crtTickGlobal = {windowStart = 0, count = 0}

--- @param mode "run"|"tick" — ticks are cheaper but globally governed.
local function RateAllow(steamid, mode)
	SyncLimits()
	mode = mode or "run"
	local now = CurTime()
	local bucket = rateBuckets[steamid]

	if (!bucket) then
		rateBuckets[steamid] = {
			lastRun = 0, windowStart = now, windowCount = 0,
			lastTick = 0, tickWindowStart = now, tickCount = 0
		}
		bucket = rateBuckets[steamid]
	end

	if (mode == "tick") then
		local minIv = LIMITS.crtTickMinInterval or 0.2

		if (now - bucket.lastTick < minIv) then
			return false, "CRT tick cooldown."
		end

		if (now - bucket.tickWindowStart > 60) then
			bucket.tickWindowStart = now
			bucket.tickCount = 0
		end

		if (bucket.tickCount >= (LIMITS.crtTickMaxPerMinute or 300)) then
			return false, "CRT tick rate limit."
		end

		if (now - crtTickGlobal.windowStart > 1) then
			crtTickGlobal.windowStart = now
			crtTickGlobal.count = 0
		end

		if (crtTickGlobal.count >= (LIMITS.crtTickGlobalPerSecond or 48)) then
			return false, "Server CRT tick budget exhausted."
		end

		bucket.lastTick = now
		bucket.tickCount = bucket.tickCount + 1
		crtTickGlobal.count = crtTickGlobal.count + 1

		return true
	end

	if (now - bucket.lastRun < (LIMITS.rateLimitSeconds or 2.5)) then
		return false, "PRISM is cooling down. Wait a moment before running again."
	end

	if (now - bucket.windowStart > 60) then
		bucket.windowStart = now
		bucket.windowCount = 0
	end

	if (bucket.windowCount >= (LIMITS.maxRunsPerMinute or 12)) then
		return false, "PRISM rate limit: too many runs this minute."
	end

	bucket.lastRun = now
	bucket.windowCount = bucket.windowCount + 1

	return true
end

--- Strip CRT for the wire: never re-send sprite blobs every tick (client caches).
--- First-load pushes are chunked so loading hundreds of sprites cannot overflow one packet.
local function PackCrtForNet(host)
	local crt = host and host._crt

	if (!istable(crt)) then
		return nil
	end

	local sprites = {}
	local push = crt.spritePush or {}
	local maxPush = (LIMITS and LIMITS.crtMaxSpritePushPerNet) or 24
	local sent = 0
	local remaining = {}

	for id in pairs(push) do
		if (sent < maxPush and istable(crt.sprites) and istable(crt.sprites[id])) then
			sprites[id] = crt.sprites[id]
			sent = sent + 1
		else
			remaining[id] = true
		end
	end

	crt.spritePush = remaining

	return {
		ops = crt.ops or {},
		widgets = crt.widgets or {},
		bg = crt.bg,
		fullscreen = crt.fullscreen == true,
		live = crt.live == true,
		vw = tonumber(crt.vw) or 0,
		vh = tonumber(crt.vh) or 0,
		sprites = sprites
	}
end

----------------------------------------------------------------
-- Lexer
----------------------------------------------------------------

-- Surface lexicon is Nation / bioresonant-flavoured (not Lua).
-- AST node kinds stay conventional internally (fn/let/if/…).
local KEYWORDS = {
	["relay"] = true, ["bind"] = true, ["when"] = true, ["elsewise"] = true,
	["cycle"] = true, ["yield"] = true, ["lit"] = true, ["dim"] = true, ["void"] = true
}

local function Lex(source)
	local tokens = {}
	local i = 1
	local line = 1
	local col = 1
	local n = #source
	local maxTokens = LIMITS.maxTokens or 8000

	local function peek(k)
		return string.sub(source, i + (k or 0), i + (k or 0))
	end

	local function advance()
		local c = peek()
		i = i + 1

		if (c == "\n") then
			line = line + 1
			col = 1
		else
			col = col + 1
		end

		return c
	end

	local function add(kind, value, l, c)
		tokens[#tokens + 1] = {kind = kind, value = value, line = l or line, col = c or col}

		if (#tokens > maxTokens) then
			return false, "Too many tokens (source too complex)."
		end

		return true
	end

	while (i <= n) do
		local c = peek()

		if (c == " " or c == "\t" or c == "\r" or c == "\n") then
			advance()
		elseif ((c == ";" and peek(1) == ";") or (c == "/" and peek(1) == "/")) then
			-- Nation line comment: ;; …   (// still accepted as legacy)
			advance()
			advance()
			while (i <= n and peek() != "\n") do
				advance()
			end
		elseif (c >= "0" and c <= "9") then
			local startL, startC = line, col
			local num = ""

			while (i <= n and ((peek() >= "0" and peek() <= "9") or peek() == ".")) do
				num = num .. advance()
			end

			local value = tonumber(num)

			if (!value) then
				return nil, string.format("Invalid number at line %d.", startL)
			end

			local ok, err = add("number", value, startL, startC)
			if (!ok) then return nil, err end
		elseif (c == "\"" ) then
			local startL, startC = line, col
			advance()
			local str = ""
			local maxStr = LIMITS.maxStringChars or 2048

			while (i <= n and peek() != "\"") do
				local ch = advance()

				if (ch == "\\") then
					local esc = advance()

					if (esc == "n") then
						str = str .. "\n"
					elseif (esc == "t") then
						str = str .. "\t"
					elseif (esc == "\"") then
						str = str .. "\""
					elseif (esc == "\\") then
						str = str .. "\\"
					else
						str = str .. esc
					end
				else
					str = str .. ch
				end

				if (#str > maxStr) then
					return nil, string.format("String too long at line %d.", startL)
				end
			end

			if (peek() != "\"") then
				return nil, string.format("Unterminated string at line %d.", startL)
			end

			advance()
			local ok, err = add("string", str, startL, startC)
			if (!ok) then return nil, err end
		elseif ((c >= "a" and c <= "z") or (c >= "A" and c <= "Z") or c == "_") then
			local startL, startC = line, col
			local ident = ""

			while (i <= n) do
				local ch = peek()

				if ((ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_") then
					ident = ident .. advance()
				else
					break
				end
			end

			if (KEYWORDS[ident]) then
				local ok, err = add(ident, ident, startL, startC)
				if (!ok) then return nil, err end
			else
				local ok, err = add("ident", ident, startL, startC)
				if (!ok) then return nil, err end
			end
		else
			local startL, startC = line, col
			local two = c .. peek(1)
			local multi = {
				["=="] = "eq", ["!="] = "ne", ["<="] = "le", [">="] = "ge",
				["&&"] = "and", ["||"] = "or"
			}

			if (multi[two]) then
				advance()
				advance()
				local ok, err = add(multi[two], two, startL, startC)
				if (!ok) then return nil, err end
			else
				local singles = {
					["("] = "lparen", [")"] = "rparen", ["{"] = "lbrace", ["}"] = "rbrace",
					["["] = "lbracket", ["]"] = "rbracket", [","] = "comma", [";"] = "semi",
					["+"] = "plus", ["-"] = "minus", ["*"] = "star", ["/"] = "slash",
					["%"] = "percent", ["="] = "assign", ["<"] = "lt", [">"] = "gt",
					["!"] = "bang", ["."] = "dot"
				}

				if (!singles[c]) then
					return nil, string.format("Unexpected character '%s' at line %d.", c, startL)
				end

				advance()
				local ok, err = add(singles[c], c, startL, startC)
				if (!ok) then return nil, err end
			end
		end
	end

	add("eof", nil, line, col)

	return tokens
end

----------------------------------------------------------------
-- Parser
----------------------------------------------------------------

local function Parse(tokens)
	local pos = 1
	local nodeCount = 0
	local maxNodes = LIMITS.maxAstNodes or 4000

	local function peek(k)
		return tokens[pos + (k or 0)]
	end

	local function advance()
		local t = tokens[pos]
		pos = pos + 1
		return t
	end

	local function check(kind)
		return peek() and peek().kind == kind
	end

	local function match(kind)
		if (check(kind)) then
			return advance()
		end
	end

	local function expect(kind, msg)
		if (check(kind)) then
			return advance()
		end

		local t = peek() or {line = 0}
		error(string.format("%s at line %d.", msg or ("Expected " .. kind), t.line or 0), 0)
	end

	local function node(kind, fields)
		nodeCount = nodeCount + 1

		if (nodeCount > maxNodes) then
			error("Program too complex (AST limit).", 0)
		end

		fields = fields or {}
		fields.kind = kind
		return fields
	end

	local parseExpr, parseStatement, parseBlock

	local function parseArgs()
		local args = {}
		expect("lparen", "Expected '('")

		if (!check("rparen")) then
			repeat
				args[#args + 1] = expect("ident", "Expected parameter name").value
			until (!match("comma"))
		end

		expect("rparen", "Expected ')'")
		return args
	end

	local function parsePrimary()
		local t = peek()

		if (!t) then
			error("Unexpected end of input.", 0)
		end

		if (match("number")) then
			return node("number", {value = tokens[pos - 1].value, line = tokens[pos - 1].line})
		end

		if (match("string")) then
			return node("string", {value = tokens[pos - 1].value, line = tokens[pos - 1].line})
		end

		if (match("lit")) then
			return node("bool", {value = true, line = tokens[pos - 1].line})
		end

		if (match("dim")) then
			return node("bool", {value = false, line = tokens[pos - 1].line})
		end

		if (match("void")) then
			return node("null", {line = tokens[pos - 1].line})
		end

		if (match("lbracket")) then
			local elements = {}
			local line = tokens[pos - 1].line

			if (!check("rbracket")) then
				repeat
					elements[#elements + 1] = parseExpr()
				until (!match("comma"))
			end

			expect("rbracket", "Expected ']'")
			return node("array", {elements = elements, line = line})
		end

		if (match("ident")) then
			local nameTok = tokens[pos - 1]
			local expr = node("ident", {name = nameTok.value, line = nameTok.line})

			while (true) do
				if (match("lparen")) then
					local args = {}

					if (!check("rparen")) then
						repeat
							args[#args + 1] = parseExpr()
						until (!match("comma"))
					end

					expect("rparen", "Expected ')'")
					expr = node("call", {callee = expr, args = args, line = nameTok.line})
				elseif (match("lbracket")) then
					local index = parseExpr()
					expect("rbracket", "Expected ']'")
					expr = node("index", {object = expr, index = index, line = nameTok.line})
				else
					break
				end
			end

			return expr
		end

		if (match("lparen")) then
			local expr = parseExpr()
			expect("rparen", "Expected ')'")
			return expr
		end

		error(string.format("Unexpected token '%s' at line %d.", tostring(t.value or t.kind), t.line or 0), 0)
	end

	local function parseUnary()
		if (match("bang") or match("minus")) then
			local op = tokens[pos - 1]
			return node("unary", {op = op.kind, expr = parseUnary(), line = op.line})
		end

		return parsePrimary()
	end

	local function parseMul()
		local expr = parseUnary()

		while (check("star") or check("slash") or check("percent")) do
			local op = advance()
			expr = node("binary", {op = op.kind, left = expr, right = parseUnary(), line = op.line})
		end

		return expr
	end

	local function parseAdd()
		local expr = parseMul()

		while (check("plus") or check("minus")) do
			local op = advance()
			expr = node("binary", {op = op.kind, left = expr, right = parseMul(), line = op.line})
		end

		return expr
	end

	local function parseCompare()
		local expr = parseAdd()

		while (check("lt") or check("le") or check("gt") or check("ge") or check("eq") or check("ne")) do
			local op = advance()
			expr = node("binary", {op = op.kind, left = expr, right = parseAdd(), line = op.line})
		end

		return expr
	end

	local function parseLogic()
		local expr = parseCompare()

		while (check("and") or check("or")) do
			local op = advance()
			expr = node("binary", {op = op.kind, left = expr, right = parseCompare(), line = op.line})
		end

		return expr
	end

	parseExpr = parseLogic

	parseBlock = function()
		expect("lbrace", "Expected '{'")
		local body = {}

		while (!check("rbrace") and !check("eof")) do
			body[#body + 1] = parseStatement()
		end

		expect("rbrace", "Expected '}'")
		return body
	end

	parseStatement = function()
		if (match("relay")) then
			local name = expect("ident", "Expected relay name")
			local params = parseArgs()
			local body = parseBlock()
			return node("fn", {name = name.value, params = params, body = body, line = name.line})
		end

		if (match("bind")) then
			local name = expect("ident", "Expected binding name")
			expect("assign", "Expected '='")
			local value = parseExpr()
			match("semi")
			return node("let", {name = name.value, value = value, line = name.line})
		end

		if (match("when")) then
			expect("lparen", "Expected '('")
			local cond = parseExpr()
			expect("rparen", "Expected ')'")
			local thenBody = parseBlock()
			local elseBody = nil

			if (match("elsewise")) then
				elseBody = parseBlock()
			end

			return node("if", {cond = cond, thenBody = thenBody, elseBody = elseBody, line = cond.line})
		end

		if (match("cycle")) then
			expect("lparen", "Expected '('")
			local cond = parseExpr()
			expect("rparen", "Expected ')'")
			local body = parseBlock()
			return node("while", {cond = cond, body = body, line = cond.line})
		end

		if (match("yield")) then
			local line = tokens[pos - 1].line
			local value = nil

			if (!check("semi") and !check("rbrace")) then
				value = parseExpr()
			end

			match("semi")
			return node("return", {value = value, line = line})
		end

		-- assignment or expression statement
		local expr = parseExpr()

		if (match("assign")) then
			if (expr.kind != "ident" and expr.kind != "index") then
				error(string.format("Invalid assignment target at line %d.", expr.line or 0), 0)
			end

			local value = parseExpr()
			match("semi")
			return node("assign", {target = expr, value = value, line = expr.line})
		end

		match("semi")
		return node("exprstmt", {expr = expr, line = expr.line})
	end

	local ok, programOrErr = pcall(function()
		local body = {}

		while (!check("eof")) do
			body[#body + 1] = parseStatement()
		end

		return node("program", {body = body})
	end)

	if (!ok) then
		return nil, tostring(programOrErr)
	end

	return programOrErr
end

----------------------------------------------------------------
-- VM
----------------------------------------------------------------

local function IsTruthy(v)
	if (v == nil or v == false) then
		return false
	end

	return true
end

local function ToString(v)
	local tv = type(v)

	if (tv == "nil") then
		return "null"
	elseif (tv == "boolean") then
		return v and "lit" or "dim"
	elseif (tv == "table") then
		if (v.__prismArray) then
			local parts = {}

			for i = 1, #v do
				parts[i] = ToString(v[i])
			end

			return "[" .. table.concat(parts, ", ") .. "]"
		end

		return "<object>"
	end

	return tostring(v)
end

local function MakeArray(values)
	local a = {__prismArray = true}

	for i, v in ipairs(values or {}) do
		a[i] = v
	end

	return a
end

local ALLOWED_AST = {
	["program"] = true, ["fn"] = true, ["let"] = true, ["assign"] = true,
	["if"] = true, ["while"] = true, ["return"] = true, ["exprstmt"] = true,
	["number"] = true, ["string"] = true, ["bool"] = true, ["null"] = true,
	["array"] = true, ["ident"] = true, ["unary"] = true, ["binary"] = true,
	["index"] = true, ["call"] = true
}

local function ValidateAst(node, depth)
	depth = depth or 0

	if (depth > 64 or !istable(node) or !ALLOWED_AST[node.kind]) then
		return false
	end

	for k, v in pairs(node) do
		if (k != "kind" and k != "op" and k != "name" and k != "value" and k != "line" and k != "params") then
			if (istable(v)) then
				if (v.kind) then
					if (!ValidateAst(v, depth + 1)) then
						return false
					end
				else
					for _, child in pairs(v) do
						if (istable(child) and child.kind and !ValidateAst(child, depth + 1)) then
							return false
						end
					end
				end
			end
		end
	end

	return true
end

local function ExecuteAst(ast, host, steamid, opts)
	opts = opts or {}
	SyncLimits()
	local isTick = opts.tick == true

	if (steamid) then
		local okRate, rateErr = RateAllow(steamid, isTick and "tick" or "run")

		if (!okRate) then
			return false, {output = {}, error = rateErr, tickRejected = isTick or nil}
		end
	end

	if (!ValidateAst(ast)) then
		return false, {output = {}, error = "Invalid or tampered executable."}
	end

	host = host or {}
	local output = {}
	local outputChars = 0
	local instructions = 0
	local startTime = SysTime()
	local maxInstr = isTick and (LIMITS.crtTickMaxInstructions or 40000) or (LIMITS.maxInstructions or 25000)
	local maxDepth = LIMITS.maxCallDepth or 32
	local maxSeconds = isTick and (LIMITS.crtTickMaxRunSeconds or 0.012) or (LIMITS.maxRunSeconds or 0.08)
	local maxOutLines = isTick and 32 or (LIMITS.maxOutputLines or 200)
	local maxOutChars = isTick and 1024 or (LIMITS.maxOutputChars or 8000)
	local maxStr = LIMITS.maxStringChars or 2048
	local maxArr = LIMITS.maxArrayLen or 256

	local function bump()
		instructions = instructions + 1

		if (instructions > maxInstr) then
			error("Instruction limit exceeded (possible infinite loop).", 0)
		end

		if ((SysTime() - startTime) > maxSeconds) then
			error("Execution time limit exceeded.", 0)
		end
	end

	local function pushOut(line)
		line = tostring(line or "")

		if (#output >= maxOutLines) then
			error("Output line limit exceeded.", 0)
		end

		if (outputChars + #line > maxOutChars) then
			error("Output size limit exceeded.", 0)
		end

		output[#output + 1] = line
		outputChars = outputChars + #line
	end

	local function clampString(s)
		s = tostring(s or "")

		if (#s > maxStr) then
			error("String length limit exceeded.", 0)
		end

		return s
	end

	-- Isolated environment: ONLY these names are visible to PRISM code.
	local env = {}
	local globals = env

	local function declare(scope, name, value)
		scope[name] = value
	end

	local function lookup(scopeStack, name)
		for i = #scopeStack, 1, -1 do
			local scope = scopeStack[i]

			if (scope[name] != nil or rawget(scope, name) != nil) then
				-- distinguish missing vs nil: use sentinel? Use separate map.
			end

			if (rawget(scope, name) != nil or (scope.__keys and scope.__keys[name])) then
				return scope, name
			end
		end

		if (rawget(globals, name) != nil or (globals.__keys and globals.__keys[name])) then
			return globals, name
		end

		return nil
	end

	local function scopeSet(scope, name, value)
		scope.__keys = scope.__keys or {}
		scope.__keys[name] = true
		scope[name] = value
	end

	local function scopeGet(scope, name)
		return scope[name]
	end

	local function findVar(scopeStack, name)
		for i = #scopeStack, 1, -1 do
			local scope = scopeStack[i]

			if (scope.__keys and scope.__keys[name]) then
				return scope
			end
		end

		if (globals.__keys and globals.__keys[name]) then
			return globals
		end
	end

	local execBlock, evalExpr

	local function callUser(fnVal, args, scopeStack)
		if (#scopeStack >= maxDepth) then
			error("Call stack depth exceeded.", 0)
		end

		local localScope = {__keys = {}}
		scopeStack[#scopeStack + 1] = localScope

		for i, param in ipairs(fnVal.params or {}) do
			scopeSet(localScope, param, args[i])
		end

		local ok, result = pcall(function()
			return execBlock(fnVal.body, scopeStack)
		end)

		scopeStack[#scopeStack] = nil

		if (!ok) then
			if (istable(result) and result.__prismReturn) then
				return result.value
			end

			error(result, 0)
		end

		return result
	end

	-- Builtins (closures closed over pushOut/host — never from player tables)
	local builtins = {}

	-- emit(...) is the Nation console write (not Lua print).
	builtins.emit = function(...)
		local n = select("#", ...)
		local parts = {}

		for i = 1, n do
			parts[i] = ToString(select(i, ...))
		end

		pushOut(table.concat(parts, "\t"))
		return nil
	end

	builtins.str = function(v)
		return clampString(ToString(v))
	end

	builtins.len = function(v)
		if (type(v) == "string") then
			return #v
		end

		if (istable(v) and v.__prismArray) then
			return #v
		end

		return 0
	end

	builtins.abs = function(n) return math.abs(tonumber(n) or 0) end
	builtins.floor = function(n) return math.floor(tonumber(n) or 0) end
	builtins.ceil = function(n) return math.ceil(tonumber(n) or 0) end
	builtins.sqrt = function(n)
		n = tonumber(n) or 0
		if (n < 0) then error("sqrt of negative number.", 0) end
		return math.sqrt(n)
	end
	builtins.min = function(a, b) return math.min(tonumber(a) or 0, tonumber(b) or 0) end
	builtins.max = function(a, b) return math.max(tonumber(a) or 0, tonumber(b) or 0) end

	builtins.clock = function()
		if (isfunction(host.clock)) then
			return clampString(host.clock())
		end

		return clampString((ix.date and ix.date.GetHeimatTimeString and ix.date.GetHeimatTimeString()) or "?")
	end

	builtins.hostname = function()
		if (isfunction(host.hostname)) then
			return clampString(host.hostname())
		end

		return "TERMINAL"
	end

	builtins.read = function(path)
		if (!isfunction(host.read)) then
			error("read() unavailable.", 0)
		end

		local ok, text = host.read(clampString(path))

		if (!ok) then
			error(tostring(text or "read failed"), 0)
		end

		return clampString(text)
	end

	builtins.write = function(path, text)
		if (!isfunction(host.write)) then
			error("write() unavailable.", 0)
		end

		local ok, err = host.write(clampString(path), clampString(text))

		if (!ok) then
			error(tostring(err or "write failed"), 0)
		end

		return true
	end

	builtins.heimat_hour = function()
		if (isfunction(host.heimat_hour)) then
			return tonumber(host.heimat_hour()) or 0
		end

		return 0
	end

	builtins.heimat_minute = function()
		if (isfunction(host.heimat_minute)) then
			return tonumber(host.heimat_minute()) or 0
		end

		return 0
	end

	builtins.mail_send = function(to, subject, body)
		if (!isfunction(host.mail_send)) then
			error("mail_send() unavailable.", 0)
		end

		local ok, err = host.mail_send(clampString(to), clampString(subject), clampString(body))

		if (ok == false) then
			error(tostring(err or "mail_send failed"), 0)
		end

		return true
	end

	builtins.mail_set_autoreply = function(match, body, fromHour, toHour)
		if (!isfunction(host.mail_set_autoreply)) then
			error("mail_set_autoreply() unavailable.", 0)
		end

		return host.mail_set_autoreply(clampString(match), clampString(body), fromHour, toHour) == true
	end

	builtins.sheet_get = function(path, row, col)
		if (!isfunction(host.sheet_get)) then
			error("sheet_get() unavailable.", 0)
		end

		return clampString(host.sheet_get(clampString(path), row, col))
	end

	builtins.sheet_set = function(path, row, col, value)
		if (!isfunction(host.sheet_set)) then
			error("sheet_set() unavailable.", 0)
		end

		return host.sheet_set(clampString(path), row, col, clampString(value)) == true
	end

	builtins.storage_free = function()
		if (!isfunction(host.storage_free)) then
			return 0
		end

		return tonumber(host.storage_free()) or 0
	end

	builtins.paint_get = function(path, x, y)
		if (!isfunction(host.paint_get)) then
			error("paint_get() unavailable.", 0)
		end

		return tonumber(host.paint_get(clampString(path), x, y)) or 0
	end

	builtins.paint_set = function(path, x, y, colorIndex)
		if (!isfunction(host.paint_set)) then
			error("paint_set() unavailable.", 0)
		end

		return host.paint_set(clampString(path), x, y, colorIndex) == true
	end

	----------------------------------------------------------------
	-- CRT (window-scoped UI / graphics) — command buffer on host._crt
	----------------------------------------------------------------

	local function ensureCrt()
		host._crt = host._crt or {
			ops = {},
			widgets = {},
			sprites = {},
			fullscreen = false,
			live = false,
			vw = 0,
			vh = 0,
			bg = {20, 24, 18}
		}
		host._crt.sprites = host._crt.sprites or {}

		return host._crt
	end

	local function crtPush(op)
		local crt = ensureCrt()
		local maxOps = (LIMITS and LIMITS.crtMaxOps) or 512

		if (#crt.ops >= maxOps) then
			error("CRT draw op limit exceeded.", 0)
		end

		crt.ops[#crt.ops + 1] = op
	end

	local function clampByte(n)
		return math.Clamp(math.floor(tonumber(n) or 0), 0, 255)
	end

	local function countSprites(crt)
		local n = 0

		for _ in pairs(crt.sprites or {}) do
			n = n + 1
		end

		return n
	end

	local function spritePixels(crt)
		local px = 0

		for _, spr in pairs(crt.sprites or {}) do
			if (istable(spr)) then
				px = px + (tonumber(spr.w) or 0) * (tonumber(spr.h) or 0)
			end
		end

		return px
	end

	builtins.crt_clear = function(r, g, b)
		local crt = ensureCrt()
		crt.ops = {}
		crt.widgets = {}
		crt.bg = {clampByte(r), clampByte(g), clampByte(b)}
		return true
	end

	builtins.crt_fullscreen = function(on)
		ensureCrt().fullscreen = IsTruthy(on)
		return true
	end

	builtins.crt_live = function(on)
		ensureCrt().live = IsTruthy(on)
		return true
	end

	--- Virtual playfield size. Client letterboxes / centers this inside the CRT panel.
	--- Mouse coords are reported in this space. Pass 0,0 (or omit) to use raw panel pixels.
	builtins.crt_resolution = function(w, h)
		local crt = ensureCrt()
		w = math.floor(tonumber(w) or 0)
		h = math.floor(tonumber(h) or 0)

		if (w <= 0 or h <= 0) then
			crt.vw = 0
			crt.vh = 0
		else
			crt.vw = math.Clamp(w, 16, 1920)
			crt.vh = math.Clamp(h, 16, 1080)
		end

		return true
	end

	builtins.crt_rect = function(x, y, w, h, r, g, b)
		crtPush({
			t = "rect",
			x = math.floor(tonumber(x) or 0),
			y = math.floor(tonumber(y) or 0),
			w = math.floor(tonumber(w) or 0),
			h = math.floor(tonumber(h) or 0),
			r = clampByte(r), g = clampByte(g), b = clampByte(b)
		})
		return true
	end

	builtins.crt_pixel = function(x, y, r, g, b)
		crtPush({
			t = "pixel",
			x = math.floor(tonumber(x) or 0),
			y = math.floor(tonumber(y) or 0),
			r = clampByte(r), g = clampByte(g), b = clampByte(b)
		})
		return true
	end

	builtins.crt_text = function(x, y, text, r, g, b)
		local maxText = (LIMITS and LIMITS.crtMaxText) or 256
		crtPush({
			t = "text",
			x = math.floor(tonumber(x) or 0),
			y = math.floor(tonumber(y) or 0),
			s = string.sub(clampString(text), 1, maxText),
			r = clampByte(r), g = clampByte(g), b = clampByte(b)
		})
		return true
	end

	builtins.crt_sprite = function(id, path)
		id = string.sub(clampString(id), 1, 32)
		path = clampString(path)
		local crt = ensureCrt()
		local maxS = (LIMITS and LIMITS.crtMaxSprites) or 512
		local maxPx = (LIMITS and LIMITS.crtMaxSpritePixels) or 524288
		local replacing = istable(crt.sprites[id])

		if (!replacing and countSprites(crt) >= maxS) then
			error("CRT sprite slot limit exceeded.", 0)
		end

		if (!isfunction(host.crt_load_sprite)) then
			error("crt_sprite() unavailable.", 0)
		end

		local ok, err = host.crt_load_sprite(id, path)

		if (ok == false) then
			error(tostring(err or "Sprite load failed."), 0)
		end

		if (spritePixels(crt) > maxPx) then
			crt.sprites[id] = nil
			error("CRT sprite pixel budget exceeded (use smaller sheets or fewer full-size slots).", 0)
		end

		-- Only newly loaded sprites are networked (client caches blobs; PackCrt chunks pushes).
		crt.spritePush = crt.spritePush or {}
		crt.spritePush[id] = true

		return true
	end

	builtins.crt_draw_sprite = function(id, dx, dy, sx, sy, sw, sh)
		id = string.sub(clampString(id), 1, 32)
		local crt = ensureCrt()

		if (!istable(crt.sprites[id])) then
			error("Unknown sprite '" .. id .. "'. Call crt_sprite first.", 0)
		end

		local spr = crt.sprites[id]
		sx = math.floor(tonumber(sx) or 0)
		sy = math.floor(tonumber(sy) or 0)
		sw = math.floor(tonumber(sw) or spr.w or 0)
		sh = math.floor(tonumber(sh) or spr.h or 0)

		crtPush({
			t = "spr",
			id = id,
			x = math.floor(tonumber(dx) or 0),
			y = math.floor(tonumber(dy) or 0),
			sx = sx, sy = sy, sw = sw, sh = sh
		})
		return true
	end

	builtins.crt_blit = function(path, dx, dy, sx, sy, sw, sh)
		path = clampString(path)
		local id = "blit:" .. string.sub(path, 1, 24)

		builtins.crt_sprite(id, path)
		return builtins.crt_draw_sprite(id, dx, dy, sx, sy, sw, sh)
	end

	--- Draw a mounted material (PNG/VTF) on the CRT only — not FS .dsi sprites.
	builtins.crt_image = function(path, x, y, w, h)
		local resolved, err = ix.cs.ResolveMaterialPath(path)

		if (!resolved) then
			error(tostring(err or "Invalid material path."), 0)
		end

		if (SERVER and !file.Exists("materials/" .. resolved, "GAME")) then
			-- Soft: still push; some packs resolve without file.Exists.
		end

		crtPush({
			t = "mat",
			p = resolved,
			x = math.floor(tonumber(x) or 0),
			y = math.floor(tonumber(y) or 0),
			w = math.floor(tonumber(w) or 32),
			h = math.floor(tonumber(h) or 32)
		})
		return true
	end

	builtins.crt_button = function(id, x, y, w, h, label)
		local crt = ensureCrt()
		local maxW = (LIMITS and LIMITS.crtMaxWidgets) or 32

		if (#crt.widgets >= maxW) then
			error("CRT widget limit exceeded.", 0)
		end

		id = string.sub(clampString(id), 1, 32)
		label = string.sub(clampString(label), 1, 48)
		crt.widgets[#crt.widgets + 1] = {
			id = id,
			x = math.floor(tonumber(x) or 0),
			y = math.floor(tonumber(y) or 0),
			w = math.floor(tonumber(w) or 40),
			h = math.floor(tonumber(h) or 20),
			label = label
		}
		crtPush({
			t = "rect",
			x = math.floor(tonumber(x) or 0),
			y = math.floor(tonumber(y) or 0),
			w = math.floor(tonumber(w) or 40),
			h = math.floor(tonumber(h) or 20),
			r = 70, g = 90, b = 50
		})
		crtPush({
			t = "text",
			x = math.floor(tonumber(x) or 0) + 4,
			y = math.floor(tonumber(y) or 0) + 2,
			s = label,
			r = 230, g = 240, b = 200
		})
		return true
	end

	builtins.crt_event = function()
		local ev = host._crtEvent
		return istable(ev) and tostring(ev.kind or "") or ""
	end

	builtins.crt_event_id = function()
		local ev = host._crtEvent
		return istable(ev) and tostring(ev.id or "") or ""
	end

	builtins.crt_dt = function()
		local ev = host._crtEvent
		return istable(ev) and (tonumber(ev.dt) or 0) or 0
	end

	builtins.crt_key = function()
		local ev = host._crtEvent

		if (!istable(ev)) then
			return ""
		end

		if (tostring(ev.kind or "") == "key") then
			return tostring(ev.id or "")
		end

		return tostring(ev.key or "")
	end

	builtins.crt_mouse_x = function()
		local ev = host._crtEvent
		return istable(ev) and (tonumber(ev.mx) or 0) or 0
	end

	builtins.crt_mouse_y = function()
		local ev = host._crtEvent
		return istable(ev) and (tonumber(ev.my) or 0) or 0
	end

	----------------------------------------------------------------
	-- Peer networking (by IP)
	----------------------------------------------------------------

	builtins.net_ip = function()
		if (!isfunction(host.net_ip)) then
			return "0.0.0.0"
		end

		return clampString(host.net_ip())
	end

	builtins.net_send = function(ip, channel, payload)
		if (!isfunction(host.net_send)) then
			error("net_send() unavailable.", 0)
		end

		local ok, err = host.net_send(clampString(ip), clampString(channel), clampString(payload))

		if (ok == false) then
			error(tostring(err or "net_send failed"), 0)
		end

		return true
	end

	builtins.net_poll = function()
		if (!isfunction(host.net_poll)) then
			return false
		end

		return host.net_poll() == true
	end

	builtins.net_from = function()
		if (!isfunction(host.net_from)) then
			return ""
		end

		return clampString(host.net_from())
	end

	builtins.net_channel = function()
		if (!isfunction(host.net_channel)) then
			return ""
		end

		return clampString(host.net_channel())
	end

	builtins.net_payload = function()
		if (!isfunction(host.net_payload)) then
			return ""
		end

		return clampString(host.net_payload())
	end

	builtins.sound_play = function(name, volScale, pitch)
		if (!isfunction(host.sound_play)) then
			error("sound_play() unavailable.", 0)
		end

		local ok, err = host.sound_play(clampString(name), volScale, pitch)

		if (ok == false) then
			error(tostring(err or "sound_play failed."), 0)
		end

		return true
	end

	builtins.sound_beep = function(volScale)
		if (!isfunction(host.sound_beep)) then
			return builtins.sound_play((ix.cs.audio and ix.cs.audio.BEEP_PATH) or "buttons/button15.wav", volScale, 100)
		end

		local ok, err = host.sound_beep(volScale)

		if (ok == false) then
			error(tostring(err or "sound_beep failed."), 0)
		end

		return true
	end

	builtins.sound_stop = function(name)
		if (!isfunction(host.sound_stop)) then
			return false
		end

		return host.sound_stop(clampString(name or ((ix.cs.audio and ix.cs.audio.BEEP_PATH) or "buttons/button15.wav"))) == true
	end

	builtins.service_arm = function(intervalSeconds)
		if (!isfunction(host.service_arm)) then
			error("service_arm() only works from an installed PRISM EXE.", 0)
		end

		local ok, errOrInterval = host.service_arm(intervalSeconds)

		if (ok == false) then
			error(tostring(errOrInterval or "service_arm failed"), 0)
		end

		return tonumber(errOrInterval) or tonumber(intervalSeconds) or 0
	end

	builtins.service_disarm = function()
		if (!isfunction(host.service_disarm)) then
			error("service_disarm() only works from an installed PRISM EXE.", 0)
		end

		local ok, err = host.service_disarm()

		if (ok == false) then
			error(tostring(err or "service_disarm failed"), 0)
		end

		return true
	end

	builtins.service_interval = function()
		if (!isfunction(host.service_interval)) then
			return 0
		end

		return tonumber(host.service_interval()) or 0
	end

	-- Terminal telemetry / residency (Drei-Sterne-OS only).
	builtins.keylog_arm = function()
		if (!isfunction(host.keylog_arm)) then error("keylog_arm() unavailable.", 0) end
		return host.keylog_arm() == true
	end
	builtins.keylog_disarm = function()
		if (!isfunction(host.keylog_disarm)) then error("keylog_disarm() unavailable.", 0) end
		return host.keylog_disarm() == true
	end
	builtins.keylog_read = function()
		if (!isfunction(host.keylog_read)) then return "" end
		return clampString(host.keylog_read())
	end
	builtins.keylog_clear = function()
		if (!isfunction(host.keylog_clear)) then return true end
		return host.keylog_clear() == true
	end
	builtins.actionlog_read = function()
		if (!isfunction(host.actionlog_read)) then return "" end
		return clampString(host.actionlog_read())
	end
	builtins.actionlog_clear = function()
		if (!isfunction(host.actionlog_clear)) then return true end
		return host.actionlog_clear() == true
	end
	builtins.agent_install = function()
		if (!isfunction(host.agent_install)) then
			error("agent_install() only works from an installed PRISM EXE.", 0)
		end
		local ok, err = host.agent_install()
		if (ok == false) then error(tostring(err or "agent_install failed"), 0) end
		return true
	end
	builtins.mail_send_exe = function(to, subject, body)
		if (!isfunction(host.mail_send_exe)) then
			error("mail_send_exe() unavailable.", 0)
		end
		local ok, err = host.mail_send_exe(clampString(to), clampString(subject), clampString(body))
		if (ok == false) then error(tostring(err or "mail_send_exe failed"), 0) end
		return true
	end
	builtins.agent_clear = function()
		if (!isfunction(host.agent_clear)) then return true end
		return host.agent_clear() == true
	end
	builtins.agent_status = function()
		if (!isfunction(host.agent_status)) then return 0, 0, 0, "" end
		local a, b, c, d = host.agent_status()
		return tonumber(a) or 0, tonumber(b) or 0, tonumber(c) or 0, clampString(d)
	end

	builtins.push = function(arr, value)
		if (!istable(arr) or !arr.__prismArray) then
			error("push() expects an array.", 0)
		end

		if (#arr >= maxArr) then
			error("Array length limit exceeded.", 0)
		end

		arr[#arr + 1] = value
		return #arr
	end

	for name, fn in pairs(builtins) do
		scopeSet(globals, name, {__prismBuiltin = true, fn = fn, name = name})
	end

	evalExpr = function(node, scopeStack)
		bump()
		local k = node.kind

		if (k == "number" or k == "string" or k == "bool") then
			if (k == "string") then
				return clampString(node.value)
			end

			return node.value
		end

		if (k == "null") then
			return nil
		end

		if (k == "array") then
			if (#node.elements > maxArr) then
				error("Array length limit exceeded.", 0)
			end

			local values = {}

			for i, el in ipairs(node.elements) do
				values[i] = evalExpr(el, scopeStack)
			end

			return MakeArray(values)
		end

		if (k == "ident") then
			local scope = findVar(scopeStack, node.name)

			if (!scope) then
				-- builtins already in globals; missing var
				error(string.format("Undefined variable '%s' at line %d.", node.name, node.line or 0), 0)
			end

			return scopeGet(scope, node.name)
		end

		if (k == "unary") then
			local v = evalExpr(node.expr, scopeStack)

			if (node.op == "bang") then
				return !IsTruthy(v)
			end

			return -(tonumber(v) or 0)
		end

		if (k == "binary") then
			if (node.op == "and") then
				local l = evalExpr(node.left, scopeStack)
				if (!IsTruthy(l)) then return l end
				return evalExpr(node.right, scopeStack)
			end

			if (node.op == "or") then
				local l = evalExpr(node.left, scopeStack)
				if (IsTruthy(l)) then return l end
				return evalExpr(node.right, scopeStack)
			end

			local l = evalExpr(node.left, scopeStack)
			local r = evalExpr(node.right, scopeStack)

			if (node.op == "plus") then
				if (type(l) == "string" or type(r) == "string") then
					return clampString(ToString(l) .. ToString(r))
				end

				return (tonumber(l) or 0) + (tonumber(r) or 0)
			end

			local ln, rn = tonumber(l) or 0, tonumber(r) or 0

			if (node.op == "minus") then return ln - rn end
			if (node.op == "star") then return ln * rn end
			if (node.op == "slash") then
				if (rn == 0) then error("Division by zero.", 0) end
				return ln / rn
			end
			if (node.op == "percent") then
				if (rn == 0) then error("Division by zero.", 0) end
				return ln % rn
			end
			if (node.op == "eq") then return l == r end
			if (node.op == "ne") then return l != r end
			if (node.op == "lt") then return ln < rn end
			if (node.op == "le") then return ln <= rn end
			if (node.op == "gt") then return ln > rn end
			if (node.op == "ge") then return ln >= rn end
		end

		if (k == "index") then
			local obj = evalExpr(node.object, scopeStack)
			local idx = evalExpr(node.index, scopeStack)

			if (type(obj) == "string") then
				local i = math.floor(tonumber(idx) or -1) + 1
				if (i < 1 or i > #obj) then return "" end
				return string.sub(obj, i, i)
			end

			if (!istable(obj) or !obj.__prismArray) then
				error("Indexing requires an array or string.", 0)
			end

			local i = math.floor(tonumber(idx) or -1) + 1
			return obj[i]
		end

		if (k == "call") then
			local callee = evalExpr(node.callee, scopeStack)
			local args = {}

			for i, a in ipairs(node.args or {}) do
				args[i] = evalExpr(a, scopeStack)
			end

			if (istable(callee) and callee.__prismBuiltin) then
				local ok, result = pcall(callee.fn, unpack(args))

				if (!ok) then
					error(tostring(result), 0)
				end

				return result
			end

			if (istable(callee) and callee.__prismFn) then
				return callUser(callee, args, scopeStack)
			end

			error(string.format("Attempt to call a non-function at line %d.", node.line or 0), 0)
		end

		error("Internal eval error: " .. tostring(k), 0)
	end

	execBlock = function(body, scopeStack)
		for _, stmt in ipairs(body or {}) do
			bump()
			local k = stmt.kind

			if (k == "fn") then
				scopeSet(scopeStack[#scopeStack] or globals, stmt.name, {
					__prismFn = true,
					name = stmt.name,
					params = stmt.params,
					body = stmt.body
				})
			elseif (k == "let") then
				local scope = scopeStack[#scopeStack] or globals
				scopeSet(scope, stmt.name, evalExpr(stmt.value, scopeStack))
			elseif (k == "assign") then
				local value = evalExpr(stmt.value, scopeStack)

				if (stmt.target.kind == "ident") then
					local scope = findVar(scopeStack, stmt.target.name)

					if (!scope) then
						error(string.format("Undefined variable '%s' at line %d.", stmt.target.name, stmt.line or 0), 0)
					end

					scopeSet(scope, stmt.target.name, value)
				elseif (stmt.target.kind == "index") then
					local obj = evalExpr(stmt.target.object, scopeStack)
					local idx = evalExpr(stmt.target.index, scopeStack)

					if (!istable(obj) or !obj.__prismArray) then
						error("Can only assign into arrays.", 0)
					end

					local i = math.floor(tonumber(idx) or -1) + 1

					if (i < 1 or i > maxArr) then
						error("Array index out of range.", 0)
					end

					obj[i] = value
				end
			elseif (k == "if") then
				if (IsTruthy(evalExpr(stmt.cond, scopeStack))) then
					execBlock(stmt.thenBody, scopeStack)
				elseif (stmt.elseBody) then
					execBlock(stmt.elseBody, scopeStack)
				end
			elseif (k == "while") then
				local guard = 0

				while (IsTruthy(evalExpr(stmt.cond, scopeStack))) do
					execBlock(stmt.body, scopeStack)
					guard = guard + 1

					if (guard > maxInstr) then
						error("While-loop guard exceeded.", 0)
					end
				end
			elseif (k == "return") then
				local value = stmt.value and evalExpr(stmt.value, scopeStack) or nil
				error({__prismReturn = true, value = value}, 0)
			elseif (k == "exprstmt") then
				evalExpr(stmt.expr, scopeStack)
			elseif (k == "fn") then
				-- already handled
			end
		end
	end

	-- Top-level: declare functions / lets, then call main()
	local okRun, runErr = pcall(function()
		local stack = {globals}
		execBlock(ast.body, stack)

		local main = globals.main

		if (!istable(main) or !main.__prismFn) then
			error("No relay main() found. Define relay main() { ... }", 0)
		end

		callUser(main, {}, stack)
	end)

	if (!okRun) then
		local msg = runErr

		if (istable(runErr) and runErr.__prismReturn) then
			-- main returned — fine
			return true, {
				output = isTick and {} or output,
				instructions = instructions,
				crt = PackCrtForNet(host)
			}
		end

		return false, {
			output = isTick and {} or output,
			error = tostring(msg),
			instructions = instructions,
			crt = PackCrtForNet(host)
		}
	end

	return true, {
		output = isTick and {} or output,
		instructions = instructions,
		crt = PackCrtForNet(host)
	}
end

--- Compile PRISM source to an opaque executable blob (NO source retained).
function ix.cs.prism.Compile(source, meta)
	SyncLimits()
	source = tostring(source or "")
	meta = meta or {}

	if (#source == 0) then
		return nil, "Empty source."
	end

	if (#source > (LIMITS.maxSourceChars or 12000)) then
		return nil, "Source exceeds size limit."
	end

	local tokens, lexErr = Lex(source)

	if (!tokens) then
		return nil, lexErr or "Lex error."
	end

	local ast, parseErr = Parse(tokens)

	if (!ast) then
		return nil, parseErr or "Parse error."
	end

	if (!ValidateAst(ast)) then
		return nil, "Internal compile validation failed."
	end

	-- Ensure main exists at compile time (walk top-level fns).
	local hasMain = false

	for _, stmt in ipairs(ast.body or {}) do
		if (stmt.kind == "fn" and stmt.name == "main") then
			hasMain = true
			break
		end
	end

	if (!hasMain) then
		return nil, "Compile failed: relay main() is required."
	end

	local name = tostring(meta.name or "PRISM App")
	name = string.sub(string.Trim(name), 1, 48)

	if (name == "") then
		name = "PRISM App"
	end

	local id = meta.id

	if (!isstring(id) or id == "" or !string.StartWith(id, "prism_")) then
		-- Stable per author+name so republishing updates the same EXE id.
		local raw = util.SHA256(tostring(meta.author or "anon") .. ":" .. string.lower(name))
		id = "prism_" .. string.sub(raw, 1, 16)
	end

	local payload = {
		v = 1,
		id = id,
		name = name,
		author = isstring(meta.author) and string.sub(meta.author, 1, 64) or nil,
		-- deliberately no "source" field
		ast = ast
	}

	local json = util.TableToJSON(payload)

	if (!json) then
		return nil, "Failed to encode executable."
	end

	local compressed = util.Compress(json)

	if (!compressed) then
		return nil, "Failed to compress executable."
	end

	local blob = util.Base64Encode(compressed)

	if (#blob > 48000) then
		return nil, "Executable too large."
	end

	return {
		id = id,
		name = name,
		author = payload.author,
		prism = true,
		bytecode = blob,
		installSize = math.max(8 * 1024, math.ceil(#blob * 0.75))
	}
end

function ix.cs.prism.DecodeExecutable(blob)
	if (!isstring(blob) or blob == "") then
		return nil, "Empty executable."
	end

	local compressed = util.Base64Decode(blob)

	if (!compressed) then
		return nil, "Corrupt executable (decode)."
	end

	local json = util.Decompress(compressed)

	if (!json) then
		return nil, "Corrupt executable (decompress)."
	end

	local payload = util.JSONToTable(json)

	if (!istable(payload) or payload.v != 1 or !istable(payload.ast)) then
		return nil, "Unsupported or corrupt executable format."
	end

	-- Strip anything that isn't needed — never accept a smuggled source field for execution path confusion.
	payload.source = nil

	if (!ValidateAst(payload.ast)) then
		return nil, "Executable failed integrity check."
	end

	return payload
end

function ix.cs.prism.RunBytecode(blob, host, steamid, opts)
	local payload, err = ix.cs.prism.DecodeExecutable(blob)

	if (!payload) then
		return false, {output = {}, error = err or "Bad executable."}
	end

	return ExecuteAst(payload.ast, host, steamid, opts)
end

function ix.cs.prism.Run(source, host, steamid, opts)
	SyncLimits()
	source = tostring(source or "")

	if (#source == 0) then
		return false, {output = {}, error = "Empty source."}
	end

	if (#source > (LIMITS.maxSourceChars or 12000)) then
		return false, {output = {}, error = "Source exceeds size limit."}
	end

	local tokens, lexErr = Lex(source)

	if (!tokens) then
		return false, {output = {}, error = lexErr or "Lex error."}
	end

	local ast, parseErr = Parse(tokens)

	if (!ast) then
		return false, {output = {}, error = parseErr or "Parse error."}
	end

	return ExecuteAst(ast, host, steamid, opts)
end
