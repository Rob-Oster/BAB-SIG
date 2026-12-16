--[[
	PRISM - in-character programming language for Drei-Sterne-OS.
	Shared docs + hard limits. The interpreter lives server-side only (sv_prism.lua).
	Player source is NEVER executed as Lua.
]]

ix.cs = ix.cs or {}
ix.cs.prism = ix.cs.prism or {}

-- Ironclad caps. Tune carefully; these are security boundaries.
-- Client present-loop can be greedy; SERVER ticks stay scarce and budgeted.
ix.cs.prism.LIMITS = {
	maxSourceChars = 12000,
	maxTokens = 8000,
	maxAstNodes = 4000,
	-- Soft complexity guard; wall-clock (maxRunSeconds) is the hard anti-hang brake.
	maxInstructions = 250000,
	maxCallDepth = 32,
	maxLocals = 128,
	maxStringChars = 2048,
	maxArrayLen = 256,
	maxOutputLines = 200,
	maxOutputChars = 8000,
	maxRunSeconds = 0.08, -- wall-clock budget per interactive Run
	rateLimitSeconds = 0.75, -- Telescope Run / cold start spacing
	maxRunsPerMinute = 60,
	-- Live CRT game ticks (authority). Sparse on purpose: client paints between ticks.
	crtTickMinInterval = 0.2, -- 5 Hz max per player
	crtTickMaxPerMinute = 300, -- 5/s * 60
	crtTickMaxRunSeconds = 0.012, -- hard wall for tick sims
	crtTickMaxInstructions = 40000,
	crtTickGlobalPerSecond = 48, -- all players combined
	-- Background services (unattended EXE ticks)
	bgMinInterval = 5, -- seconds between runs of the same service
	bgMaxRunsPerTick = 8, -- global cap every ~2s timer
	bgTickHint = 2,
	-- CRT / in-window graphics (draw command buffer per run)
	crtMaxOps = 1536,
	crtMaxText = 256,
	crtMaxWidgets = 48,
	-- Many CoC-style icon IDs OK; pixel budget is the real memory governor.
	crtMaxSprites = 512,
	crtMaxSpriteDim = 128, -- per-axis on loaded .dsi sprites
	crtMaxSpritePixels = 524288, -- resident pixels (~32×128² or 512×32²)
	crtMaxSpritePushPerNet = 24, -- first-load blobs per authority reply (rest deferred)
	-- Peer datagrams (addressed by IP, not machine id)
	netMaxPayload = 768,
	netMaxInbox = 48,
	netMaxSendPerRun = 24,
	-- Speakers (world / PDA / headphones hook)
	soundMaxPerRun = 8
}

--[[
	Documentation as articles (Telescope left-nav + search).
	DLabel truncates long single strings; never dump one mega-DOC into a label.
]]

ix.cs.prism.ARTICLES = {
	{
		id = "overview",
		title = "Overview",
		tags = "intro language sandbox",
		body = [[PRISM (Programmable Reasoning Interface for Station Modules) is the Nation's
terminal dialect for Drei-Sterne-OS. Programs are REPLAYED as relay-units inside
a sealed sandbox. They cannot touch other players, the world, or the OS kernel.

File extension: <b>.prm</b>

<i>(OOC) This is NOT Lua. Close, but no cigar.</i>

Every runnable script must define <b>relay main()</b>. Telescope Studio invokes main()
when you press Run. Installed EXEs re-enter main() on each Run (and on CRT input
events; see CRT UI).

Docs use the same markup tags as chat (<b>bold</b>, <i>italic</i>, <u>underline</u>, colour, font, links).]]
	},
	{
		id = "quickstart",
		title = "Quick Start",
		tags = "example hello",
		body = [[relay main() {
    emit("Hello, Nation");
    bind x = 2 + 2;
    emit(x);
}]]
	},
	{
		id = "syntax",
		title = "Syntax & Keywords",
		tags = "comments keywords types variables",
		body = [[COMMENTS
  ;; line comment (preferred)
  // legacy line comment (still accepted)

KEYWORDS
  relay     declare a callable unit
  bind      bind a name to a value
  when      conditional branch
  elsewise  alternate branch
  cycle     repeat while condition is lit
  yield     leave a relay with an optional value
  lit       boolean yes / on
  dim       boolean no / off
  void      empty value

TYPES
  number, string ("like this"), bool (lit/dim), void, array [a, b, c] (0-based)

VARIABLES
  bind name = expression;
  name = expression;   ;; reassignment after bind]]
	},
	{
		id = "control",
		title = "Relays & Control Flow",
		tags = "functions when cycle operators",
		body = [[RELAYS
relay add(a, b) {
    yield a + b;
}

relay main() {
    emit(add(3, 4));
}

CONTROL FLOW
when (condition) {
    ...
} elsewise {
    ...
}

cycle (condition) {
    ...
}

OPERATORS
  Arithmetic: + - * / %
  Compare: == != < <= > >=
  Logic: && || !
  Unary: - !
  Strings concatenate with +.]]
	},
	{
		id = "library",
		title = "Built-in Library",
		tags = "emit read write mail sheet paint storage",
		body = [[emit(...)            Write to Telescope / app Output
str(value)           Convert to string
len(value)           String or array length
abs floor ceil sqrt min max
clock()              Heimat time string
heimat_hour() / heimat_minute()
hostname()           This computer's name
read(path) / write(path, text)   ;; read returns "" if the file is missing

mail_send(to, subject, body)
mail_set_autoreply(match, body, fromHour, toHour)
sheet_get / sheet_set(path, row, col[, value])
storage_free()
paint_get / paint_set(path, x, y[, colorIndex])  ;; .dsi indexed images

net_ip() / net_send(ip, channel, text)
net_poll() / net_from() / net_channel() / net_payload()

CRT: see article "CRT UI & Graphics"
crt_image(path, x, y, w, h)  ;; mounted materials/ PNG (CRT only)
Arrays: bind a = [1, 2, 3]; emit(a[0]); push(a, 4);]]
	},
	{
		id = "crt",
		title = "CRT UI & Graphics",
		tags = "ui derma canvas draw button widget game",
		body = [[The CRT library draws inside Drei-Sterne-OS only (never the real GMod HUD).
Ops are collected during a run and painted on the client afterward.

<b>DISPLAY</b>
  crt_fullscreen(lit/dim)  ;; whole computer window (not GMod)
  crt_live(lit/dim)        ;; enable rate-limited authority ticks while focused
  crt_resolution(w, h)     ;; virtual playfield; client centers + scales in the CRT panel
                           ;; mouse x/y are in this space. 0,0 = raw panel pixels (top-left)

<b>DIRECT DRAW</b>
  crt_clear / crt_rect / crt_text / crt_pixel

<b>SPRITES</b> (.dsi sheets; direction via source rects)
  crt_sprite("hero", "/Documents/hero.dsi")  ;; <=128x128, up to 512 slots
  crt_draw_sprite("hero", dx, dy[, sx, sy, sw, sh])
  crt_blit(path, dx, dy[, sx, sy, sw, sh])
  Palette index 0 = transparent (skipped when drawing). Paint blank canvases
  start clear; use index 0 as eraser.
  Prefer atlases + source rects. Pixel budget (~0.5M) caps total RAM/net:
  e.g. dozens of 128x128 sheets OR hundreds of small icons, not both maxed.

<b>WIDGETS</b>
  crt_button(id, x, y, w, h, "OK")

<b>EVENTS</b> (re-enter main)
  crt_event()       ;; "" | "click" | "tick" | "key"
  crt_event_id()    ;; button id or key name
  crt_dt()          ;; seconds since last tick (tick events)
  crt_key()         ;; same as event_id when event is key
  crt_mouse_x() / crt_mouse_y()

<b>LIVE GAMES</b>
  Client repaints between ticks (greedy OK). Server ticks are scarce (~5 Hz,
  short VM budget, global governor) so complex sims must stay cheap on authority.
  Put pretty animation on the client present; put scoring / combat on ticks.

Caps: ops / widgets / sprites / text / tick budgets (see security).]]
	},
	{
		id = "sound",
		title = "Sound & Speakers",
		tags = "audio beep volume tray headphones speaker",
		body = [=[Programs play through the terminal speakers. Tray ♪ sets master volume.

  sound_play("buttons/button15.wav"[, volumeScale 0..1[, pitch 50..200]])
  sound_beep([volumeScale])    ;; convenience → buttons/button15.wav
  sound_stop("path.wav")

Pass a real path under sound/ (paste what the server mounts). Optional OOC
prefix lockdown: Helix config csSoundPrefixRestrict (default off).

ORIGIN
  Desktop / rack → computer entity.
  PDA on the floor → the world item.
  PDA in inventory → you (the operator).
  Headphones (later) → private only; hook ixCSHeadphonesActive.

Tray mute / volume multiplies volumeScale. Caps: few plays per run.]=]
	},
	{
		id = "services",
		title = "Services & Agents",
		tags = "background service_arm keylog agent mail_send_exe",
		body = [[service_arm(intervalSeconds)  Arm THIS installed EXE as a background service
service_disarm()
service_interval()            0 if not armed (min interval 5s OOC)

agent_install() / agent_clear() / agent_status()
keylog_arm / keylog_disarm / keylog_read / keylog_clear
actionlog_read / actionlog_clear
mail_send_exe(to, subject, body)  Attach THIS EXE to mail

These tools only affect the sandboxed OS (desktop typing + mail). They cannot
touch Garry's Mod, other players' real keyboards, or the host PC.]]
	},
	{
		id = "security",
		title = "Security Model",
		tags = "sandbox limits errors",
		body = [[* Interpreted by a dedicated VM; source is never compiled as Lua.
* Instruction count, call depth, string size, CRT ops, and wall time are capped.
* Runs are rate-limited per operator session.
* Host APIs only affect this machine's simulated filesystem, mail, and CRT.

Compile errors report line numbers. Runtime errors stop and print to Output.]]
	},
	{
		id = "compile",
		title = "Compiling to EXE",
		tags = "telescope bytecode diskette publish",
		body = [[Telescope Studio can Compile PRISM source into a .exe package.

* The executable stores bytecode only; your .prm source is NOT embedded.
* Keep .prm files private if you want exclusive control of the source.
* Compiled apps install on this machine and can publish to an inserted diskette.
* Running an EXE uses the same sandboxed VM (rate limits still apply).
* Copy .prm source to a floppy with File Explorer (right-click > Copy to A:).]]
	},
	{
		id = "examples",
		title = "Examples",
		tags = "countdown note autoreply beacon agent",
		body = [[;; countdown
relay main() {
    bind i = 5;
    cycle (i > 0) {
        emit(i);
        i = i - 1;
    }
    emit("liftoff");
}

;; CRT hello
relay main() {
    crt_clear(20, 24, 18);
    crt_text(12, 12, "PRISM CRT", 200, 220, 140);
    crt_button("ping", 12, 40, 80, 24, "PING");
    when (crt_event() == "click") {
        when (crt_event_id() == "ping") {
            emit("pong");
        }
    }
}

;; note file
relay main() {
    write("/Documents/prism_note.txt", "Logged from PRISM");
    emit(read("/Documents/prism_note.txt"));
}

;; Heimat-window autoreply
relay main() {
    mail_set_autoreply("", "Duty officer unavailable.", 22, 6);
    emit("Autoreply armed.");
}

;; background beacon
relay main() {
    bind stamp = clock();
    write("/Documents/beacon.txt", "Last pulse: " + stamp);
    when (service_interval() == 0) {
        service_arm(60);
    }
}]]
	},
	{
		id = "networking",
		title = "Ship Networking",
		tags = "peer ip multiplayer datagram lan",
		body = [[PRISM peers address each other by IP (LAN lease or WAN when applicable),
not by opaque machine ids.

  net_ip()                      This host's primary address string
  net_send(ip, channel, text)   Datagram to a reachable IP (same /24 LAN, or self)
  net_poll()                    lit if a message was taken from the inbox
  net_from() / net_channel() / net_payload()   Last polled message

Channels are short names (e.g. "game", "chat"). Payload is a string (size-capped).
Inbox is per-machine and capped. Unreachable / offline targets fail net_send.

Example:
relay main() {
    when (net_poll()) {
        emit(net_from() + " " + net_channel() + ": " + net_payload());
    }
    net_send("10.0.0.5", "ping", "hello");
}

Authoritative ship games: run a service EXE on a rack and have clients net_send
to that host's IP.]]
	}
}

function ix.cs.prism.GetArticle(id)
	id = tostring(id or "")

	for _, article in ipairs(ix.cs.prism.ARTICLES or {}) do
		if (article.id == id) then
			return article
		end
	end
end

function ix.cs.prism.SearchArticles(query)
	query = string.lower(string.Trim(tostring(query or "")))
	local out = {}

	for _, article in ipairs(ix.cs.prism.ARTICLES or {}) do
		if (query == "") then
			out[#out + 1] = article
		else
			local hay = string.lower(table.concat({
				article.id or "",
				article.title or "",
				article.tags or "",
				article.body or ""
			}, " "))

			if (string.find(hay, query, 1, true)) then
				out[#out + 1] = article
			end
		end
	end

	return out
end

-- Legacy single-string dump (avoid feeding to DLabel; use ARTICLES in UI).
-- Strip chat-style markup for plain-text dumps (legacy DOC / emit).
function ix.cs.prism.StripMarkup(text)
	text = tostring(text or "")
	text = text:gsub("<.->", "")
	text = text:gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&")
	return text
end

function ix.cs.prism.BuildLegacyDoc()
	local chunks = {}

	for _, article in ipairs(ix.cs.prism.ARTICLES or {}) do
		chunks[#chunks + 1] = string.upper(tostring(article.title or article.id))
		chunks[#chunks + 1] = string.rep("=", 24)
		chunks[#chunks + 1] = ix.cs.prism.StripMarkup(article.body or "")
		chunks[#chunks + 1] = ""
	end

	return table.concat(chunks, "\n")
end

ix.cs.prism.DOC = ix.cs.prism.BuildLegacyDoc()

-- Keep DOC in sync if articles are patched at runtime.
function ix.cs.prism.RefreshDoc()
	ix.cs.prism.DOC = ix.cs.prism.BuildLegacyDoc()
end

-- Convenience for UI: never return nil.
function ix.cs.prism.GetArticles()
	return ix.cs.prism.ARTICLES or {}
end
