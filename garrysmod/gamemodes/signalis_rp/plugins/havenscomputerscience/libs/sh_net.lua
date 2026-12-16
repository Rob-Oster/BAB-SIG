--[[
	Wireless network simulation (edict-friendly).
	No cable entities — radios associate by world distance to infra props.

	Address scopes on every machine interface:
	  loopback  — always 127.0.0.1 (local services)
	  local     — LAN / DHCP lease (private)
	  global    — WAN / public (only on gateway hosts, or nil)
]]

ix.cs = ix.cs or {}
ix.cs.net = ix.cs.net or {}

ix.config.Add("csWifiMapWide", false, "When enabled, Haven CS wireless radios cover the entire map (range checks ignored).", nil, {
	category = "Haven's Computer Science"
})

ix.config.Add("csBncdShipWide", true, "When enabled, any online BNCD provides nation/FTL DNS relay to every LAN on the map (ship-wide uplink). When disabled, only LANs meshed to that BNCD get the relay.", nil, {
	category = "Haven's Computer Science"
})

function ix.cs.net.IsMapWide()
	return ix.config.Get("csWifiMapWide", false) == true
end

function ix.cs.net.IsBncdShipWide()
	return ix.config.Get("csBncdShipWide", true) == true
end

ix.cs.net.LOOPBACK = "127.0.0.1"
-- Nation DNS is not authored here — BNCD only relays access to the greater network.
ix.cs.net.BNCD_DNS_RELAY = "198.18.0.1"
ix.cs.net.LAN_GATEWAY_HOST = 1
ix.cs.net.DHCP_START_HOST = 2
ix.cs.net.DHCP_END_HOST = 254

ix.cs.net.INFRA_CLASSES = {
	"ix_haven_wireless_router",
	"ix_haven_access_point",
	"ix_haven_radio_repeater",
	"ix_haven_server_rack",
	"ix_haven_bncd"
}

ix.cs.net.MACHINE_CLASSES = {
	"ix_haven_desktop_computer",
	"ix_haven_server_rack"
}

function ix.cs.net.FormatAddress(a, b, c, d)
	return string.format("%d.%d.%d.%d", a or 10, b or 0, c or 0, d or 1)
end

function ix.cs.net.ParseAddress(addr)
	if (!isstring(addr)) then
		return nil
	end

	local a, b, c, d = string.match(addr, "^(%d+)%.(%d+)%.(%d+)%.(%d+)$")

	if (!a) then
		return nil
	end

	return tonumber(a), tonumber(b), tonumber(c), tonumber(d)
end

function ix.cs.net.IsLoopbackAddress(addr)
	addr = string.lower(string.Trim(tostring(addr or "")))

	return addr == "127.0.0.1" or addr == "localhost" or addr == "::1"
end

function ix.cs.net.IsPrivateAddress(addr)
	local a, b = ix.cs.net.ParseAddress(addr)

	if (!a) then
		return false
	end

	if (a == 10) then
		return true
	end

	if (a == 192 and b == 168) then
		return true
	end

	if (a == 172 and b >= 16 and b <= 31) then
		return true
	end

	return false
end

function ix.cs.net.LanAddressFromHost(host)
	return ix.cs.net.FormatAddress(10, 0, 0, math.Clamp(tonumber(host) or 2, 1, 254))
end

--- Documentation-range WAN-looking address (not a real public IP).
function ix.cs.net.AllocateWanAddress(networkId)
	local hash = tonumber(util.CRC(networkId or "wan"), 10) or 1

	return ix.cs.net.FormatAddress(198, 51, 100, (hash % 254) + 1)
end

--- Stable locally-administered MAC derived from machine id (persists across restarts).
function ix.cs.net.DeriveMac(machineId)
	local crc = tonumber(util.CRC(tostring(machineId or "cs") .. ":mac"), 10) or 0
	local hex = string.format("%08X", crc % 4294967296)

	return string.format("02:CS:%s:%s:%s:%s", string.sub(hex, 1, 2), string.sub(hex, 3, 4), string.sub(hex, 5, 6), string.sub(hex, 7, 8))
end

function ix.cs.net.DefaultInterface(machineId)
	return {
		name = "Wireless LAN",
		mac = ix.cs.net.DeriveMac(machineId),
		-- Dual-stack awareness for programs / tools:
		loopback = ix.cs.net.LOOPBACK,
		localAddress = "0.0.0.0",
		globalAddress = nil,
		-- Primary bind address for most apps (LAN when up, else loopback-only mode uses 127.0.0.1 explicitly).
		address = "0.0.0.0",
		mask = "255.255.255.0",
		gateway = nil,
		dns = nil, -- LAN DNS (DC / router)
		dnsNation = nil, -- BNCD relay into the greater nation's directory (not authored locally)
		uplink = nil, -- e.g. "BNCD-1"
		link = "disconnected",
		networkId = nil,
		ssid = nil,
		signal = 0,
		dhcp = false
	}
end

--- Can this machine reach targetAddr given its interfaces?
-- @return ok, scope ("loopback"|"local"|"global"|nil), reason?
function ix.cs.net.CanReach(state, targetAddr)
	targetAddr = string.Trim(tostring(targetAddr or ""))

	if (ix.cs.net.IsLoopbackAddress(targetAddr)) then
		return true, "loopback"
	end

	local iface = state and state.net and state.net.interfaces and state.net.interfaces[1]

	if (!iface) then
		return false, nil, "No interface."
	end

	if (targetAddr == iface.localAddress or targetAddr == iface.address) then
		return true, "local"
	end

	if (iface.globalAddress and targetAddr == iface.globalAddress) then
		return true, "global"
	end

	if (iface.link == "connected" and ix.cs.net.IsPrivateAddress(targetAddr)) then
		local a1, b1, c1 = ix.cs.net.ParseAddress(iface.localAddress)
		local a2, b2, c2 = ix.cs.net.ParseAddress(targetAddr)

		-- Same /24 LAN.
		if (a1 and a2 and a1 == a2 and b1 == b2 and c1 == c2) then
			return true, "local"
		end
	end

	if (iface.link == "connected" and iface.globalAddress and !ix.cs.net.IsPrivateAddress(targetAddr) and !ix.cs.net.IsLoopbackAddress(targetAddr)) then
		-- Host with a WAN address can originate toward globals (sim).
		return true, "global"
	end

	return false, nil, "Unreachable."
end

function ix.cs.net.GetPluginModels()
	local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get("havenscomputerscience")

	return (plugin and plugin.models) or {}
end

function ix.cs.net.GetSpawnCategory()
	local plugin = ix.plugin and ix.plugin.Get and ix.plugin.Get("havenscomputerscience")

	return (plugin and plugin.spawnCategory) or "Helix: Haven's Computers"
end
