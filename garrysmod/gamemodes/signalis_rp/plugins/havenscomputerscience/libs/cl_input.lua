--[[
	Keyboard helpers for Drei-Sterne-OS windows.
	Tab / Shift+Tab cycle text fields; multiline editors indent instead.

	Also reports characters typed into the CS desktop to the server when an
	IC keylogger is armed — only while the shell frame is open (never global).
]]

if (!CLIENT) then return end

ix.cs = ix.cs or {}
ix.cs.ui = ix.cs.ui or {}

local function IsShiftDown()
	return input.IsKeyDown(KEY_LSHIFT) or input.IsKeyDown(KEY_RSHIFT)
end

local lastKeySend = 0

local function ReportTerminalKey(text)
	if (!IsValid(ix.cs.shell and ix.cs.shell.frame)) then
		return
	end

	text = tostring(text or "")

	if (text == "" or #text > 64) then
		return
	end

	local now = CurTime()

	if (now - lastKeySend < 0.02) then
		return
	end

	lastKeySend = now

	net.Start("ixCSTerminalInput")
		net.WriteString("key")
		net.WriteString(string.sub(text, 1, 64))
	net.SendToServer()
end

--- Hook a DTextEntry so IC keylog can see terminal typing (shell open only).
function ix.cs.ui.BindTerminalKeyReport(entry)
	if (!IsValid(entry) or entry._ixCSKeyReport) then
		return
	end

	entry._ixCSKeyReport = true
	local prev = entry.OnChange

	entry.OnChange = function(s)
		local text = s:GetText() or ""
		local caret = s:GetCaretPos() or #text

		if (caret > 0) then
			ReportTerminalKey(string.sub(text, math.max(1, caret), caret))
		end

		if (isfunction(prev)) then
			prev(s)
		end
	end
end

--- Bind ordered DTextEntry panels so Tab advances and Shift+Tab retreats.
function ix.cs.ui.BindTabCycle(entries)
	if (!istable(entries)) then
		return
	end

	local list = {}

	for _, entry in ipairs(entries) do
		if (IsValid(entry)) then
			list[#list + 1] = entry
		end
	end

	for i, entry in ipairs(list) do
		ix.cs.ui.BindTerminalKeyReport(entry)
		local prevTyped = entry.OnKeyCodeTyped

		entry.OnKeyCodeTyped = function(s, code)
			if (code == KEY_TAB) then
				local target

				if (IsShiftDown()) then
					target = list[i - 1] or list[#list]
				else
					target = list[i + 1] or list[1]
				end

				if (IsValid(target)) then
					target:RequestFocus()
					target:OnGetFocus()
				end

				return true
			end

			if (isfunction(prevTyped)) then
				return prevTyped(s, code)
			end
		end
	end
end

--- Make a multiline DTextEntry insert/remove indentation on Tab / Shift+Tab.
-- @param entry DTextEntry
-- @param indent string[opt="\t"]
function ix.cs.ui.BindEditorIndent(entry, indent)
	if (!IsValid(entry)) then
		return
	end

	indent = indent or "\t"
	ix.cs.ui.BindTerminalKeyReport(entry)
	local prevTyped = entry.OnKeyCodeTyped

	entry.OnKeyCodeTyped = function(s, code)
		if (code == KEY_TAB) then
			local text = s:GetText() or ""
			local caret = s:GetCaretPos() or #text

			if (IsShiftDown()) then
				-- Unindent: strip leading indent from the current line.
				local lineStart = 1

				for i = caret, 1, -1 do
					if (string.sub(text, i, i) == "\n") then
						lineStart = i + 1
						break
					end

					if (i == 1) then
						lineStart = 1
					end
				end

				local before = string.sub(text, 1, lineStart - 1)
				local after = string.sub(text, lineStart)
				local stripped = after
				local removed = 0

				if (string.StartWith(after, indent)) then
					stripped = string.sub(after, #indent + 1)
					removed = #indent
				elseif (string.StartWith(after, "    ")) then
					stripped = string.sub(after, 5)
					removed = 4
				elseif (string.StartWith(after, " ")) then
					stripped = string.sub(after, 2)
					removed = 1
				end

				s:SetText(before .. stripped)
				s:SetCaretPos(math.max(lineStart - 1, caret - removed))
			else
				local before = string.sub(text, 1, caret)
				local after = string.sub(text, caret + 1)
				s:SetText(before .. indent .. after)
				s:SetCaretPos(caret + #indent)
			end

			return true
		end

		if (isfunction(prevTyped)) then
			return prevTyped(s, code)
		end
	end
end
