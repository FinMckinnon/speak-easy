-- Primed lines: a Say, Yell or Emote line a trigger chose outside an instance
-- waits for a real key press or click, the hardware events the game asks for.
-- A small prompt keeps the line visible when the player prefers the Speak key.
local ADDON, L = ...

L.Prime = {}

BINDING_HEADER_SPEAKEASY = L.Text.ADDON_NAME
BINDING_NAME_SPEAKEASY_SPEAK = L.Text.BINDING_SPEAK

-- Keys that never send a primed line: closing things, opening chat, modifiers.
local IGNORED_KEYS = {
    ESCAPE = true, ENTER = true,
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
}

local pending
local prompt
local listener
local worldHooked

-- input: nothing
-- output: nothing
-- Sends a waiting line from a hardware event, when the player lets the next
-- key or click send primed lines.
local function SendWaiting()
    if pending and L.Db.Settings().speakOnAnyKey then
        L.Prime.Speak()
    end
end

-- input: the key that went down or up
-- output: nothing
-- Sends a waiting line from a key press, leaving the key's own binding alone.
local function OnKey(key)
    if pending and not IGNORED_KEYS[key] then
        SendWaiting()
    end
end

-- input: nothing
-- output: nothing
-- Writes the prompt's position into the settings.
local function SavePosition()
    local point, _, _, x, y = prompt:GetPoint()
    local saved = L.Db.Settings().prompt
    saved.point, saved.x, saved.y = point, x, y
end

-- input: nothing
-- output: nothing
-- Shows the seconds left and the key to press, clearing the line once it expires.
local function Tick()
    if not pending then
        return
    end

    local left = pending.expires - GetTime()
    if left <= 0 then
        L.Prime.Clear()
        return
    end

    local key = GetBindingKey("SPEAKEASY_SPEAK") or L.Text.PROMPT_NO_KEY
    prompt.title:SetText(L.Text.PROMPT_TITLE:format(key, math.ceil(left)))
end

-- input: nothing
-- output: nothing
-- Builds the movable prompt. Right click dismisses it. A click can't send the
-- line: since Retail 12.1.7 a mouse click on an addon frame doesn't count as
-- the key press chat needs, so only the Speak key sends.
local function Build()
    prompt = CreateFrame("Button", "SpeakEasyPrompt", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    prompt:SetSize(340, 56)
    prompt:SetFrameStrata("HIGH")
    prompt:SetClampedToScreen(true)
    prompt:SetMovable(true)
    prompt:EnableMouse(true)
    prompt:RegisterForDrag("LeftButton")
    prompt:RegisterForClicks("RightButtonUp")

    -- A plain colour fill, which needs no texture file, so the prompt shows on
    -- every client; the tooltip edge goes round it where backdrops exist.
    local background = prompt:CreateTexture(nil, "BACKGROUND")
    background:SetPoint("TOPLEFT", 4, -4)
    background:SetPoint("BOTTOMRIGHT", -4, 4)
    background:SetColorTexture(0, 0, 0, 0.85)

    if prompt.SetBackdrop then
        prompt:SetBackdrop({
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 16,
        })
    end

    prompt.title = prompt:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    prompt.title:SetPoint("TOPLEFT", 10, -8)

    prompt.text = prompt:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    prompt.text:SetPoint("TOPLEFT", 10, -24)
    prompt.text:SetPoint("RIGHT", -10, 0)
    prompt.text:SetJustifyH("LEFT")

    local saved = L.Db.Settings().prompt
    prompt:SetPoint(saved.point or "CENTER", UIParent, saved.point or "CENTER", saved.x or 0, saved.y or 180)

    prompt:SetScript("OnDragStart", prompt.StartMoving)
    prompt:SetScript("OnDragStop", L.Util.Safe(function(self)
        self:StopMovingOrSizing()
        SavePosition()
    end))
    prompt:SetScript("OnClick", L.Util.Safe(function()
        L.Prime.Clear()
    end))
    prompt:SetScript("OnUpdate", L.Util.Safe(Tick))
end

-- input: resolved text, an emote token or nil, and SAY or YELL
-- output: nothing
-- Holds a line for the Speak key, replacing any line already waiting.
function L.Prime.Set(text, emote, channel)
    pending = {
        text = text,
        emote = emote,
        channel = channel,
        expires = GetTime() + L.Db.Settings().primeTimeout,
    }

    -- Sent silently with the next key press or click; the prompt is only for manual mode.
    if L.Db.Settings().speakOnAnyKey then
        return
    end

    if not prompt then
        Build()
    end

    prompt.text:SetText(L.Util.Escape(text))
    Tick()
    prompt:Show()
end

-- input: nothing
-- output: the waiting line's text, or nil
-- Returns the line waiting for the Speak key.
function L.Prime.Pending()
    return pending and pending.text
end

-- input: nothing
-- output: nothing
-- Drops the waiting line and hides the prompt.
function L.Prime.Clear()
    pending = nil
    if prompt then
        prompt:Hide()
    end
end

-- input: nothing
-- output: true when a waiting line was sent
-- Sends the waiting line. Must run from a key press or click.
function L.Prime.Speak()
    if not pending or GetTime() >= pending.expires then
        L.Prime.Clear()
        return false
    end

    local line = pending
    L.Prime.Clear()
    L.Play.Send(line.text, line.emote, line.channel)

    if L.Triggers and L.Triggers.debug then
        L.Util.Print(L.Text.DEBUG_PREFIX .. L.Text.DEBUG_PRIME_SENT:format(line.channel))
    end

    return true
end

-- input: nothing
-- output: nothing
-- Watches the keyboard and the world so a primed line can go out with the
-- next key press or click, such as your next ability or the release of the
-- click that started a gather.
function L.Prime.ListenForKeys()
    -- A key press is the hardware event the game asks for, and the key still
    -- reaches its own binding as normal. Keyboard settings cannot change in
    -- combat, so this is set up once outside it and only checks the setting on
    -- each press.
    if not listener and not InCombatLockdown() then
        listener = CreateFrame("Frame", "SpeakEasyKeyListener", UIParent)
        listener:EnableKeyboard(true)
        listener:SetPropagateKeyboardInput(true)
        listener:SetScript("OnKeyDown", L.Util.Safe(function(_, key) OnKey(key) end))
        listener:SetScript("OnKeyUp", L.Util.Safe(function(_, key) OnKey(key) end))
    end

    -- A click on the world is a hardware event too. Hooking the world's own
    -- handlers leaves the click alone, and the release of the click that
    -- starts a gather sends the line that gather primed. This is set up once
    -- outside combat, like the key listener.
    if not worldHooked and not InCombatLockdown() then
        local world = _G.WorldFrame
        if world and world.HookScript then
            world:HookScript("OnMouseDown", L.Util.Safe(SendWaiting))
            world:HookScript("OnMouseUp", L.Util.Safe(SendWaiting))
            worldHooked = true
        end
    end
end

-- Called by the Speak key binding in Bindings.xml. Does nothing while
-- primed lines go out with the next key press or click instead.
SpeakEasy_Speak = L.Util.Safe(function()
    if not L.Db.Settings().speakOnAnyKey then
        L.Prime.Speak()
    end
end)
