--[[
	Server-side wireless association + DHCP + BNCD uplink.

	LAN authority:
	  1. Domain Controller (DHCP + local DNS tip)
	  2. Else Wireless Router (DHCP + gateway)
	  3. Else ephemeral lease

	Nation / FTL directory access:
	  Does NOT originate on ship entities. An online BNCD relays access to the
	  greater nation's bioresonant network (DNS forwarder + uplink flag).
]]

if (!SERVER) then return end

ix.cs = ix.cs or {}
ix.cs.net = ix.cs.net or {}
ix.cs.net.networks = ix.cs.net.networks or {}
ix.cs.net.bncdIndex = ix.cs.net.bncdIndex or {}

local function DistSqr(a, b)
	return a:DistToSqr(b)
end

function ix.cs.net.GetNetwork(networkId)
	if (!isstring(networkId) or networkId == "") then
		return nil
	end

	return ix.cs.net.networks[networkId]
end

function ix.cs.net.EnsureNetwork(networkId, opts)
	opts = opts or {}

	if (!isstring(networkId) or networkId == "") then
		return nil
	end

	local net = ix.cs.net.networks[networkId]

	if (!net) then
		net = {
			id = networkId,
			ssid = opts.ssid or "DREI-STERNE",
			wanAddress = opts.wanAddress or ix.cs.net.AllocateWanAddress(networkId),
			gateway = opts.gateway or ix.cs.net.LanAddressFromHost(ix.cs.net.LAN_GATEWAY_HOST),
			leases = {},
			usedHosts = {
				[ix.cs.net.LAN_GATEWAY_HOST] = true
			},
			dhcpAuthority = nil -- { kind = "router"|"domain", machineId?, networkId }
		}
		ix.cs.net.networks[networkId] = net
	end

	if (opts.ssid) then
		net.ssid = opts.ssid
	end

	if (opts.wanAddress) then
		net.wanAddress = opts.wanAddress
	end

	if (opts.gateway) then
		net.gateway = opts.gateway
	end

	if (opts.dhcpAuthority) then
		local incoming = opts.dhcpAuthority
		local current = net.dhcpAuthority

		-- Domain controller always outranks router; routers only claim if no DC.
		if (!current) then
			net.dhcpAuthority = incoming
		elseif (incoming.kind == "domain") then
			net.dhcpAuthority = incoming
		elseif (current.kind != "domain" and incoming.kind == "router") then
			net.dhcpAuthority = incoming
		end
	end

	return net
end

function ix.cs.net.SetDhcpAuthority(networkId, authority)
	local net = ix.cs.net.EnsureNetwork(networkId)

	if (!net) then
		return
	end

	net.dhcpAuthority = authority
end

function ix.cs.net.RegisterBncd(ent)
	if (!IsValid(ent)) then
		return
	end

	ix.cs.net.bncdIndex[ent:EntIndex()] = ent

	local networkId = ent.GetNetworkID and ent:GetNetworkID() or ""

	if (isstring(networkId) and networkId != "") then
		ix.cs.net.EnsureNetwork(networkId, {
			ssid = (ent.GetSSID and ent:GetSSID()) or "DREI-STERNE"
		})
	end
end

function ix.cs.net.UnregisterBncd(ent)
	if (!IsValid(ent)) then
		return
	end

	ix.cs.net.bncdIndex[ent:EntIndex()] = nil
end

--- Find an online BNCD that can relay nation DNS for this LAN.
function ix.cs.net.FindBncdUplink(networkId)
	local shipWide = ix.cs.net.IsBncdShipWide and ix.cs.net.IsBncdShipWide()
	local best

	for _, ent in pairs(ix.cs.net.bncdIndex) do
		if (!IsValid(ent)) then
			continue
		end

		if (ent.GetOnline and !ent:GetOnline()) then
			continue
		end

		local bncdNet = ent.GetNetworkID and ent:GetNetworkID() or ""

		if (shipWide or (isstring(networkId) and networkId != "" and bncdNet == networkId)) then
			best = ent
			break
		end
	end

	-- Fallback scan if index empty (map reload edge).
	if (!IsValid(best)) then
		for _, ent in ipairs(ents.FindByClass("ix_haven_bncd")) do
			if (IsValid(ent) and (!ent.GetOnline or ent:GetOnline())) then
				local bncdNet = ent:GetNetworkID() or ""

				if (shipWide or bncdNet == networkId) then
					best = ent
					ix.cs.net.bncdIndex[ent:EntIndex()] = ent
					break
				end
			end
		end
	end

	if (!IsValid(best)) then
		return nil
	end

	return {
		ent = best,
		unitTag = (best.GetUnitTag and best:GetUnitTag()) or "BNCD-1",
		dnsRelay = ix.cs.net.BNCD_DNS_RELAY,
		networkId = best:GetNetworkID()
	}
end

local function NextFreeHost(net, preferred)
	preferred = tonumber(preferred)

	if (preferred and preferred >= ix.cs.net.DHCP_START_HOST and preferred <= ix.cs.net.DHCP_END_HOST and !net.usedHosts[preferred]) then
		return preferred
	end

	for host = ix.cs.net.DHCP_START_HOST, ix.cs.net.DHCP_END_HOST do
		if (!net.usedHosts[host]) then
			return host
		end
	end

	return nil
end

--- Issue or renew a LAN lease for machineId on networkId.
function ix.cs.net.RequestDhcpLease(networkId, machineId, opts)
	opts = opts or {}
	local net = ix.cs.net.EnsureNetwork(networkId, {ssid = opts.ssid})

	if (!net or !isstring(machineId) or machineId == "") then
		return nil
	end

	local existing = net.leases[machineId]

	if (existing and existing.host) then
		net.usedHosts[existing.host] = true
		existing.renewedAt = os.time()

		local uplink = ix.cs.net.FindBncdUplink(networkId)

		return {
			localAddress = ix.cs.net.LanAddressFromHost(existing.host),
			gateway = net.gateway,
			dns = (net.dhcpAuthority and net.dhcpAuthority.dns) or net.gateway,
			dnsNation = uplink and uplink.dnsRelay or nil,
			uplink = uplink and uplink.unitTag or nil,
			mask = "255.255.255.0",
			wanAddress = net.wanAddress,
			dhcp = net.dhcpAuthority != nil,
			authority = net.dhcpAuthority and net.dhcpAuthority.kind or "ephemeral"
		}
	end

	local preferred = opts.preferredHost
	local host = NextFreeHost(net, preferred)

	if (!host) then
		-- Exhausted — fall back to hash (may collide; RP scale).
		local hash = tonumber(util.CRC(networkId .. ":" .. machineId), 10) or 2
		host = (hash % 253) + 2
	end

	net.usedHosts[host] = true
	net.leases[machineId] = {
		host = host,
		issuedAt = os.time(),
		renewedAt = os.time()
	}

	local uplink = ix.cs.net.FindBncdUplink(networkId)

	return {
		localAddress = ix.cs.net.LanAddressFromHost(host),
		gateway = net.gateway,
		dns = (net.dhcpAuthority and net.dhcpAuthority.dns) or net.gateway,
		dnsNation = uplink and uplink.dnsRelay or nil,
		uplink = uplink and uplink.unitTag or nil,
		mask = "255.255.255.0",
		wanAddress = net.wanAddress,
		dhcp = net.dhcpAuthority != nil,
		authority = net.dhcpAuthority and net.dhcpAuthority.kind or "ephemeral"
	}
end

--- Collect live radio sources (router / AP / repeater / rack radio).
function ix.cs.net.GetRadioSources()
	local sources = {}

	for _, className in ipairs(ix.cs.net.INFRA_CLASSES or {}) do
		for _, ent in ipairs(ents.FindByClass(className)) do
			if (!IsValid(ent) or !ent.GetRadioRange) then
				continue
			end

			local range = ent:GetRadioRange() or 0

			if (range <= 0) then
				continue
			end

			local networkId = ent.GetNetworkID and ent:GetNetworkID() or ""

			if (!isstring(networkId) or networkId == "") then
				continue
			end

			-- Routers seed network + claim DHCP if no DC authority yet.
			if (className == "ix_haven_wireless_router") then
				ix.cs.net.EnsureNetwork(networkId, {
					ssid = (ent.GetSSID and ent:GetSSID()) or "DREI-STERNE",
					dhcpAuthority = {kind = "router", networkId = networkId}
				})
			else
				ix.cs.net.EnsureNetwork(networkId, {
					ssid = (ent.GetSSID and ent:GetSSID()) or "DREI-STERNE"
				})
			end

			-- BNCD is an uplink relay, not a client AP preference winner over routers.
			if (className == "ix_haven_bncd") then
				if (ent.GetOnline and !ent:GetOnline()) then
					continue
				end

				ix.cs.net.RegisterBncd(ent)
			end

			sources[#sources + 1] = {
				ent = ent,
				pos = ent:GetPos(),
				range = range,
				rangeSqr = range * range,
				networkId = networkId,
				ssid = (ent.GetSSID and ent:GetSSID()) or "DREI-STERNE",
				class = className,
				isGateway = className == "ix_haven_wireless_router",
				isBncd = className == "ix_haven_bncd"
			}
		end
	end

	return sources
end

--- Find best radio for a world position. Returns source table or nil.
function ix.cs.net.FindBestSignal(pos)
	if (!pos) then
		return nil
	end

	local mapWide = ix.cs.net.IsMapWide and ix.cs.net.IsMapWide()
	local best, bestScore

	for _, src in ipairs(ix.cs.net.GetRadioSources()) do
		local d2 = DistSqr(pos, src.pos)

		if (!mapWide and d2 > src.rangeSqr) then
			continue
		end

		local signal = 1

		if (!mapWide and src.range > 0) then
			signal = 1 - math.sqrt(d2) / src.range
		elseif (mapWide and src.range > 0) then
			signal = 1 / (1 + math.sqrt(d2) / 4096)
		end

		-- Prefer routers/APs for client association; BNCD is uplink, not the usual AP.
		local score = signal + (src.isGateway and 0.05 or 0) - (src.isBncd and 0.12 or 0)

		if (!bestScore or score > bestScore) then
			bestScore = score
			best = src
			best.signal = math.Clamp(signal, 0, 1)
		end
	end

	return best
end

local function ApplyLeaseToInterface(iface, state, lease, networkId, ssid, signal, bIsGatewayHost)
	iface.loopback = ix.cs.net.LOOPBACK
	iface.link = "connected"
	iface.networkId = networkId
	iface.ssid = ssid
	iface.signal = signal or 0
	iface.mask = lease.mask or "255.255.255.0"
	iface.gateway = lease.gateway
	iface.dns = lease.dns -- LAN / domain DNS
	iface.dnsNation = lease.dnsNation -- BNCD nation relay (nil if no uplink)
	iface.uplink = lease.uplink
	iface.dhcp = lease.dhcp == true
	iface.dhcpAuthority = lease.authority
	iface.localAddress = lease.localAddress
	iface.address = lease.localAddress

	-- Global/WAN: ship hosts only get a nation-facing address when BNCD uplink exists
	-- AND this host is the LAN gateway/DC. Otherwise clients see uplink via dnsNation.
	if (bIsGatewayHost and lease.dnsNation) then
		iface.globalAddress = lease.wanAddress
	elseif (bIsGatewayHost) then
		iface.globalAddress = lease.wanAddress -- local WAN sim without nation directory
	else
		iface.globalAddress = nil
	end

	state.net.address = iface.localAddress
	state.net.loopback = iface.loopback
	state.net.localAddress = iface.localAddress
	state.net.globalAddress = iface.globalAddress
	state.net.networkId = networkId
	state.net.gateway = iface.gateway
	state.net.dns = iface.dns
	state.net.dnsNation = iface.dnsNation
	state.net.uplink = iface.uplink
end

local function ClearInterface(iface, state)
	iface.loopback = ix.cs.net.LOOPBACK
	iface.link = "disconnected"
	iface.networkId = nil
	iface.ssid = nil
	iface.signal = 0
	iface.localAddress = "0.0.0.0"
	iface.address = "0.0.0.0"
	iface.globalAddress = nil
	iface.gateway = nil
	iface.dns = nil
	iface.dnsNation = nil
	iface.uplink = nil
	iface.dhcp = false
	iface.dhcpAuthority = nil

	state.net.address = "0.0.0.0"
	state.net.loopback = ix.cs.net.LOOPBACK
	state.net.localAddress = "0.0.0.0"
	state.net.globalAddress = nil
	state.net.networkId = nil
	state.net.gateway = nil
	state.net.dns = nil
	state.net.dnsNation = nil
	state.net.uplink = nil
end

--- Promote a machine's Domain Controller service to DHCP authority for its LAN.
function ix.cs.net.BindDomainDhcp(networkId, machineId, domainId)
	if (!isstring(networkId) or networkId == "") then
		return false
	end

	local dnsHost = ix.cs.net.LanAddressFromHost(2)
	local net = ix.cs.net.EnsureNetwork(networkId)

	-- Reserve .2 for the DC if possible.
	local lease = ix.cs.net.RequestDhcpLease(networkId, machineId, {preferredHost = 2})

	ix.cs.net.SetDhcpAuthority(networkId, {
		kind = "domain",
		machineId = machineId,
		domainId = domainId,
		dns = (lease and lease.localAddress) or dnsHost
	})

	return true, lease
end

--- Update a machine state's wireless interface from a world entity or raw Vector (PDAs).
function ix.cs.net.RefreshMachineLink(state, worldEntOrPos)
	if (!istable(state)) then
		return
	end

	state.net = state.net or {}
	state.net.interfaces = state.net.interfaces or {ix.cs.net.DefaultInterface(state.machineId)}

	local iface = state.net.interfaces[1]
	iface.loopback = ix.cs.net.LOOPBACK

	if (!isstring(iface.mac) or iface.mac == "") then
		iface.mac = ix.cs.net.DeriveMac(state.machineId)
	end

	local worldEnt = IsValid(worldEntOrPos) and worldEntOrPos or nil
	local pos = nil

	if (worldEnt) then
		pos = worldEnt:GetPos()
	elseif (isvector(worldEntOrPos)) then
		pos = worldEntOrPos
	end

	local className = worldEnt and worldEnt:GetClass() or ""
	local best = pos and ix.cs.net.FindBestSignal(pos) or nil

	-- Server rack with its own radio: always on its network; may be DC gateway host.
	if (className == "ix_haven_server_rack") then
		local networkId = worldEnt.GetNetworkID and worldEnt:GetNetworkID() or ""

		if (isstring(networkId) and networkId != "") then
			ix.cs.net.EnsureNetwork(networkId, {
				ssid = (worldEnt.GetSSID and worldEnt:GetSSID()) or "DREI-STERNE"
			})

			-- If this rack hosts DC+DHCP, bind authority.
			local dc = state.services and state.services.domainController

			if (dc and dc.dhcp != false) then
				ix.cs.net.BindDomainDhcp(networkId, state.machineId, dc.domainId)
			end

			local lease = ix.cs.net.RequestDhcpLease(networkId, state.machineId, {
				ssid = worldEnt:GetSSID(),
				preferredHost = (dc and 2) or nil
			})

			local net = ix.cs.net.GetNetwork(networkId)
			local isGateway = net and net.dhcpAuthority and net.dhcpAuthority.kind == "domain" and net.dhcpAuthority.machineId == state.machineId

			ApplyLeaseToInterface(iface, state, lease, networkId, worldEnt:GetSSID(), 1, isGateway)
			return iface
		end
	end

	if (!best) then
		ClearInterface(iface, state)
		return iface
	end

	local dc = state.services and state.services.domainController

	if (dc and dc.dhcp != false) then
		ix.cs.net.BindDomainDhcp(best.networkId, state.machineId, dc.domainId)
	end

	local lease = ix.cs.net.RequestDhcpLease(best.networkId, state.machineId, {
		ssid = best.ssid,
		preferredHost = (dc and 2) or nil
	})

	local net = ix.cs.net.GetNetwork(best.networkId)
	local isGateway = false

	if (net and net.dhcpAuthority) then
		if (net.dhcpAuthority.kind == "domain" and net.dhcpAuthority.machineId == state.machineId) then
			isGateway = true
		end
	end

	-- Pure routers aren't machine sessions; desktop never gets WAN.
	ApplyLeaseToInterface(iface, state, lease, best.networkId, best.ssid, best.signal, isGateway)

	return iface
end

--- Auto-adopt networkId from nearest router/rack if this AP/repeater is blank.
function ix.cs.net.AdoptNetworkFromNeighbors(ent, backhaulRange)
	if (!IsValid(ent)) then
		return
	end

	local existing = ent.GetNetworkID and ent:GetNetworkID() or ""

	if (isstring(existing) and existing != "") then
		return existing
	end

	local mapWide = ix.cs.net.IsMapWide and ix.cs.net.IsMapWide()
	backhaulRange = backhaulRange or 2048
	local rangeSqr = backhaulRange * backhaulRange
	local best, bestD

	for _, className in ipairs({"ix_haven_wireless_router", "ix_haven_server_rack"}) do
		for _, other in ipairs(ents.FindByClass(className)) do
			if (!IsValid(other) or other == ent) then
				continue
			end

			local nid = other.GetNetworkID and other:GetNetworkID() or ""

			if (!isstring(nid) or nid == "") then
				continue
			end

			local d2 = DistSqr(ent:GetPos(), other:GetPos())

			if ((mapWide or d2 <= rangeSqr) and (!bestD or d2 < bestD)) then
				bestD = d2
				best = other
			end
		end
	end

	if (IsValid(best)) then
		local nid = best:GetNetworkID()
		ent:SetNetworkID(nid)

		if (ent.SetSSID and best.GetSSID) then
			ent:SetSSID(best:GetSSID())
		end

		ix.cs.net.EnsureNetwork(nid, {ssid = best:GetSSID()})

		return nid
	end

	return nil
end
