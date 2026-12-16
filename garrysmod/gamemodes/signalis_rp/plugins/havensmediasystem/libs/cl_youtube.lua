if not CLIENT then return end

ix.havenMedia = ix.havenMedia or {}
ix.havenMedia.youtube = ix.havenMedia.youtube or {}

local panels = {} -- [key] = { panel, youtubeID, ready, volume }

local function buildHTML(videoID)
	-- Tiny hidden player. Volume + seek driven from Lua.
	return [[
<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<style>html,body{margin:0;background:#000;overflow:hidden}#p{width:1px;height:1px}</style>
</head>
<body>
<div id="p"></div>
<script>
var tag=document.createElement('script');
tag.src="https://www.youtube.com/iframe_api";
document.head.appendChild(tag);
var player=null, ready=false, wantTime=0, wantVol=50, wantPlay=true;
function onYouTubeIframeAPIReady(){
  player=new YT.Player('p',{
    width:1,height:1,videoId:]] .. string.format("%q", videoID) .. [[,
    playerVars:{autoplay:1,controls:0,disablekb:1,fs:0,modestbranding:1,rel:0,playsinline:1},
    events:{
      onReady:function(e){
        ready=true;
        try{e.target.setVolume(wantVol);e.target.seekTo(wantTime,true);if(wantPlay)e.target.playVideo();else e.target.pauseVideo();}catch(err){}
        console.log("YT_READY");
      },
      onStateChange:function(e){
        console.log("YT_STATE:"+e.data);
      },
      onError:function(e){
        console.log("YT_ERROR:"+e.data);
      }
    }
  });
}
function ytSeek(t){wantTime=t;if(ready&&player&&player.seekTo){try{player.seekTo(t,true);}catch(e){}}}
function ytVol(v){wantVol=v;if(ready&&player&&player.setVolume){try{player.setVolume(v);}catch(e){}}}
function ytPlay(){wantPlay=true;if(ready&&player&&player.playVideo){try{player.playVideo();}catch(e){}}}
function ytPause(){wantPlay=false;if(ready&&player&&player.pauseVideo){try{player.pauseVideo();}catch(e){}}}
function ytStop(){if(ready&&player&&player.stopVideo){try{player.stopVideo();}catch(e){}}}
</script>
</body>
</html>
]]
end

function ix.havenMedia.youtube.Stop(key)
	local entry = panels[key]
	if not entry then return end

	if IsValid(entry.panel) then
		entry.panel:Remove()
	end

	panels[key] = nil
end

function ix.havenMedia.youtube.StopAll()
	for key in pairs(panels) do
		ix.havenMedia.youtube.Stop(key)
	end
end

function ix.havenMedia.youtube.Play(key, youtubeID, offset, volume01, paused)
	if not isstring(youtubeID) or youtubeID == "" then
		return false
	end

	offset = math.max(0, tonumber(offset) or 0)
	volume01 = math.Clamp(tonumber(volume01) or 0.7, 0, 1)
	local volPct = math.floor(volume01 * 100)

	local existing = panels[key]
	if existing and existing.youtubeID == youtubeID and IsValid(existing.panel) then
		-- Volume updates freely; seek only when drifted or forced
		if math.abs((existing.appliedOffset or 0) - offset) > 1.25 or existing.forceSeek then
			existing.panel:RunJavascript(string.format("ytSeek(%s);", offset))
			existing.appliedOffset = offset
			existing.forceSeek = nil
			existing.anchorReal = RealTime()
			existing.anchorOffset = offset
		else
			-- Keep estimated offset advancing while playing so drift checks stay sane
			if not paused and existing.anchorReal and existing.anchorOffset then
				existing.appliedOffset = existing.anchorOffset + (RealTime() - existing.anchorReal)
			end
		end

		if math.abs((existing.volume or 0) - volume01) > 0.02 then
			existing.panel:RunJavascript(string.format("ytVol(%d)", volPct))
			existing.volume = volume01
		end

		if existing.paused ~= paused then
			existing.panel:RunJavascript(paused and "ytPause();" or "ytPlay();")
			existing.paused = paused
			if not paused then
				existing.anchorReal = RealTime()
				existing.anchorOffset = existing.appliedOffset or offset
			end
		end

		return true
	end

	ix.havenMedia.youtube.Stop(key)

	local panel = vgui.Create("DHTML")
	panel:SetSize(2, 2)
	panel:SetPos(-100, -100)
	panel:SetVisible(true)
	panel:SetMouseInputEnabled(false)
	panel:SetKeyboardInputEnabled(false)
	panel:SetHTML(buildHTML(youtubeID))

	panel:AddFunction("console", "log", function(msg)
		-- swallow
	end)

	timer.Create("ixHavenYTInit_" .. key, 0.5, 8, function()
		if not IsValid(panel) then
			timer.Remove("ixHavenYTInit_" .. key)
			return
		end

		panel:RunJavascript(string.format("ytSeek(%s);ytVol(%d);%s", offset, volPct, paused and "ytPause();" or "ytPlay();"))
	end)

	panels[key] = {
		panel = panel,
		youtubeID = youtubeID,
		volume = volume01,
		appliedOffset = offset,
		anchorReal = RealTime(),
		anchorOffset = offset,
		paused = paused == true,
		forceSeek = true
	}

	return true
end

function ix.havenMedia.youtube.SetVolume(key, volume01)
	local entry = panels[key]
	if not entry or not IsValid(entry.panel) then return end

	volume01 = math.Clamp(tonumber(volume01) or 0, 0, 1)
	entry.volume = volume01
	entry.panel:RunJavascript(string.format("ytVol(%d)", math.floor(volume01 * 100)))
end

function ix.havenMedia.youtube.IsActive(key)
	local entry = panels[key]
	return entry and IsValid(entry.panel)
end

function ix.havenMedia.youtube.Count()
	local n = 0
	for _, entry in pairs(panels) do
		if entry and IsValid(entry.panel) then
			n = n + 1
		end
	end
	return n
end
