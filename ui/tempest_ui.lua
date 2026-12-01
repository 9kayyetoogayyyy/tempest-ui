-- Tempest UI: the Evenesce library (pinned upstream commit, one small patch) + the hub's options adapter.
-- Returns the Library table. tempest.lua loads it with loadstring(game:HttpGet(...))().
pcall(function() if getgenv().Evenesce then getgenv().Evenesce:Unload() end end)
local EVENESCE_URL = "https://raw.githubusercontent.com/whosnetworph/evenesce/83164c7d4a5d6a0b22302314f2942926bbfbb489/library.lua"
local EvLibrary
do
    local src = game:HttpGet(EVENESCE_URL)
    -- patch: also accept rbxasset:// icons (Tempest's logo comes from getcustomasset)
    src = src:gsub('if string%.match%(p1, "%^rbxassetid://"%) then', 'if string.match(p1, "^rbxassetid://") or string.match(p1, "^rbxasset://") then', 1)
    local fn, err = loadstring(src, "=evenesce")
    assert(fn, "Evenesce failed to compile: " .. tostring(err))
    EvLibrary = fn()
end
-- Tempest UI adapter: the hub's options API (Options[id].Value / SetValue / OnChanged / SetValues)
-- on top of the Evenesce library. Multi dropdown values are sets: { [name] = true }.
return (function(Ev)
    local K = { Options = {}, Toggles = {}, unloadCbs = {}, logo = nil }
    local Options = K.Options
    local ICONS = { Main = "layout-dashboard", Visuals = "eye", Farms = "swords", Player = "user", Safety = "shield",
        Misc = "wrench", Settings = "settings", Travel = "map-pin", Combat = "crosshair" }

    local function newOpt(id, kind, value)
        local o = { Type = kind, Value = value, cbs = {} }
        function o:OnChanged(fn) table.insert(self.cbs, fn) pcall(fn, self.Value) end
        function o:fire() for _, fn in ipairs(self.cbs) do task.spawn(pcall, fn, self.Value) end end
        if id then Options[id] = o if kind == "Toggle" then K.Toggles[id] = o end end
        return o
    end
    local function toSet(v)
        local s = {}
        if type(v) == "table" then
            for k, x in pairs(v) do
                if type(k) == "number" then s[tostring(x)] = true elseif x == true then s[k] = true end
            end
        end
        return s
    end
    local function toList(v)
        local l = {}
        if type(v) == "table" then
            for k, x in pairs(v) do
                if type(k) == "number" then table.insert(l, x) elseif x == true then table.insert(l, k) end
            end
        end
        return l
    end
    local function keyOf(v)
        if typeof(v) == "EnumItem" then return v end
        if type(v) == "string" and v ~= "None" and v ~= "" then
            local ok, k = pcall(function() return Enum.KeyCode[v] end)
            if ok then return k end
        end
        return nil
    end

    local Box = {}
    Box.__index = Box
    function Box:AddToggle(id, o)
        local obj
        local t = self.sec:Toggle({ Name = o.Text, Default = o.Default or false, Callback = function(v)
            if not obj or obj.Value == v then return end
            obj.Value = v
            if o.Callback then task.spawn(pcall, o.Callback, v) end
            obj:fire()
        end })
        obj = newOpt(id, "Toggle", t.Value)
        function obj:SetValue(v) t:Set(v and true or false) end
        local wrap = { obj = obj }
        local sec = self.sec
        function wrap:AddKeybind(kid, ko)
            local key = keyOf(ko.Default)
            pcall(function() t:Keybind({ Name = ko.Text or o.Text, Mode = ko.Mode or "Toggle", Default = key }) end)
            newOpt(kid, "KeyPicker", key and key.Name or "None")
            return wrap
        end
        function wrap:AddColorPicker(cid, co)
            local cobj
            local cp = sec:Colorpicker({ Name = co.Text or (o.Text .. " colour"), Default = co.Default, Callback = function(c)
                if cobj then cobj.Value = c cobj:fire() end
            end })
            cobj = newOpt(cid, "ColorPicker", cp.Value)
            function cobj:SetValue(c) cp:Set(c) end
            return wrap
        end
        wrap.AddKeyPicker = wrap.AddKeybind
        return wrap
    end
    function Box:AddSlider(id, o)
        local obj
        local suffix = tostring(o.Suffix or ""):gsub("^%s+", "")
        local float = 1 / (10 ^ (o.Rounding or 0))
        local s = self.sec:Slider({ Name = o.Text, Min = o.Min, Max = o.Max, Default = o.Default, Float = float, Suffix = suffix,
            Callback = function(v)
                if not obj or obj.Value == v then return end
                obj.Value = v
                if o.Callback then task.spawn(pcall, o.Callback, v) end
                obj:fire()
            end })
        obj = newOpt(id, "Slider", s.Value)
        function obj:SetValue(v) s:Set(v) end
        return obj
    end
    function Box:AddDropdown(id, o)
        local obj
        local multi = o.Multi == true
        local d = self.sec:Dropdown({ Name = o.Text, Options = o.Values or {}, MultiSelect = multi,
            Default = multi and toList(o.Default) or o.Default,
            Callback = function(v)
                if not obj then return end
                obj.Value = multi and toSet(v) or v
                if o.Callback then task.spawn(pcall, o.Callback, obj.Value) end
                obj:fire()
            end })
        obj = newOpt(id, "Dropdown", multi and toSet(d.Value) or d.Value)
        obj.Multi, obj.Values = multi, o.Values or {}
        function obj:SetValue(v)
            d:Set(multi and toList(v) or v)
            obj.Value = multi and toSet(d.Value) or d.Value
            obj:fire()
        end
        function obj:SetValues(list)
            local keep = obj.Value
            obj.Values = list
            d:Refresh(list)
            if multi then
                d:Set(toList(keep), true)
                obj.Value = toSet(d.Value)
            elseif keep ~= nil and table.find(list, keep) then
                d:Set(keep, true)
                obj.Value = keep
            else
                obj.Value = nil
            end
        end
        return obj
    end
    function Box:AddInput(id, o)
        local obj
        local tb = self.sec:Textbox({ Name = o.Text, Placeholder = o.Placeholder, Default = o.Default, NoDivider = o.NoDivider,
            Callback = function(v)
                if not obj then return end
                v = tostring(v or "")
                if o.Numeric then v = v:gsub("[^%d]", "") end
                if obj.Value == v then return end
                obj.Value = v
                if o.Callback then task.spawn(pcall, o.Callback, v) end
                obj:fire()
            end })
        obj = newOpt(id, "Input", tostring(o.Default or ""))
        function obj:SetValue(v)
            v = tostring(v or "")
            tb:Set(1, v)
            obj.Value = v
            obj:fire()
        end
        return obj
    end
    function Box:AddButton(o)
        return self.sec:Button({ Name = o.Text, Callback = function() task.spawn(pcall, o.Func) end })
    end
    function Box:AddLabel(text)
        local p = self.sec:Paragraph({ Title = tostring(text or "") })
        return { SetText = function(_, t) pcall(function() p:SetTitle(tostring(t)) end) end }
    end
    function Box:AddDivider() end
    -- a blank row of a given height, for custom content (e.g. a 3D preview)
    function Box:AddRow(h)
        local ok, row = pcall(function() return self.sec:AddRow(h, true) end)
        return ok and row and row.Instance or nil
    end

    local function wrapSub(sub)
        return {
            AddLeftGroupbox = function(_, name) return setmetatable({ sec = sub:Section({ Name = name }) }, Box) end,
            AddRightGroupbox = function(_, name) return setmetatable({ sec = sub:Section({ Name = name, Side = "Right" }) }, Box) end,
        }
    end

    function K:SetFolder() end
    function K:OnUnload(fn) table.insert(K.unloadCbs, fn) end
    function K:Unload()
        if K.unloaded then return end
        K.unloaded = true
        for _, fn in ipairs(K.unloadCbs) do pcall(fn) end
        pcall(function() Ev:Unload() end)
    end
    function K:SetToggleKey(key) local k = keyOf(key) if k then Ev.MenuKeybind = k end end
    -- keybind list: hidden until a toggle (or a loaded config) turns it on
    Ev.KeybindsHidden = true
    function K:SetKeybindList(on, pinned)
        Ev.KeybindsHidden = not on
        if pinned ~= nil then Ev.KeybindPinned = pinned and true or false end
        local kl = Ev.KeybindListObj
        if not kl then return end
        pcall(function()
            if Ev.KeybindsHidden then kl.Frame:FadeDescendants(false)
            else kl:ApplyState() end
        end)
    end
    function K:SetScale(s) pcall(function() Ev:SetUIScale(s) end) end


    -- Tempest extras on top of Evenesce: border light, sub-tab bar, section glow lines,
    -- grid backdrop, sidebar footer, and our own notifications with a countdown bar
    local RS, TS, TextService = game:GetService("RunService"), game:GetService("TweenService"), game:GetService("TextService")
    local BLUE, NAVY_EL = Color3.fromRGB(61, 139, 255), Color3.fromRGB(15, 19, 32)
    local function new(class, props, parent)
        local o = Instance.new(class)
        for k, v in pairs(props) do o[k] = v end
        o.Parent = parent
        return o
    end
    local function corner(o, r) new("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
    local function fadeLine(o, peak)
        new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, peak or 0.2),
            NumberSequenceKeypoint.new(1, 1) }) }, o)
    end
    K.decoConns = {}
    local function hook(sig, fn) local c = sig:Connect(fn) table.insert(K.decoConns, c) return c end
    K:OnUnload(function()
        for _, c in ipairs(K.decoConns) do pcall(c.Disconnect, c) end
        if K.notifyGui then pcall(K.notifyGui.Destroy, K.notifyGui) end
    end)

    -- notifications ---------------------------------------------------------------
    local function notifyGui()
        if K.notifyGui and K.notifyGui.Parent then return K.notifyGui end
        local parent = (gethui and gethui()) or game:GetService("CoreGui")
        local g = new("ScreenGui", { Name = "TempestNotify", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 1000,
            ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, parent)
        local list = new("Frame", { Name = "List", BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.new(1, -18, 1, -18), Size = UDim2.fromOffset(330, 600) }, g)
        new("UIListLayout", { VerticalAlignment = Enum.VerticalAlignment.Bottom, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
        K.notifyGui = g
        return g
    end
    local notifyOrder = 0
    function K:Notify(title, text, dur)
        dur = dur or 4
        local ok = pcall(function()
            local list = notifyGui().List
            notifyOrder += 1
            local slot = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(330, 64), LayoutOrder = notifyOrder, ClipsDescendants = false }, list)
            local card = new("Frame", { BackgroundColor3 = Color3.fromRGB(13, 16, 24), BackgroundTransparency = 0.04, Size = UDim2.fromScale(1, 1),
                Position = UDim2.fromOffset(360, 0) }, slot)
            corner(card, 12)
            new("UIStroke", { Color = Color3.fromRGB(31, 40, 64), Thickness = 1 }, card)
            local img = new("ImageLabel", { BackgroundTransparency = 1, Image = K.logo or "", Position = UDim2.fromOffset(12, 14), Size = UDim2.fromOffset(34, 34) }, card)
            local tl = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 10), Size = UDim2.new(1, -66, 0, 18),
                Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.new(1, 1, 1), TextXAlignment = Enum.TextXAlignment.Left,
                Text = tostring(title or "Tempest"), TextTruncate = Enum.TextTruncate.AtEnd }, card)
            local dl = new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 30), Size = UDim2.new(1, -66, 0, 26),
                Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = Color3.fromRGB(127, 138, 166), TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, Text = tostring(text or "") }, card)
            local need = TextService:GetTextSize(dl.Text, 13, Enum.Font.Gotham, Vector2.new(264, 1000)).Y
            if need > 26 then slot.Size = UDim2.fromOffset(330, 38 + need + 10) dl.Size = UDim2.new(1, -66, 0, need) end
            local bar = new("Frame", { BackgroundColor3 = BLUE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -1),
                Size = UDim2.new(1, -24, 0, 2) }, card)
            corner(bar, 2)
            local glow = new("UIStroke", { Color = BLUE, Transparency = 0.6, Thickness = 1 }, bar)
            local ease = TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
            TS:Create(card, ease, { Position = UDim2.fromOffset(0, 0) }):Play()
            TS:Create(bar, TweenInfo.new(dur, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 2) }):Play()
            task.delay(dur, function()
                local out = TS:Create(card, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(360, 0) })
                out:Play()
                out.Completed:Wait()
                slot:Destroy()
            end)
        end)
        if not ok then pcall(function() Ev:Notification({ Name = title, Description = text, Duration = dur }) end) end
    end

    function K.Decorate(W)
        local items = W.Items
        local main = items.MainFrame.Instance
        -- 1. light running around the border
        local stroke = new("UIStroke", { Color = BLUE, Thickness = 1.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Transparency = 0 }, main)
        local sg = new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.42, 0.85),
            NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(0.58, 0.85), NumberSequenceKeypoint.new(1, 0.85) }),
            Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(31, 79, 158)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(188, 216, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(31, 79, 158)) }) }, stroke)

        -- 2. hide the sub-tab dropdown and the folder icon; our tab bar takes their place
        local function hideStock()
            for _, it in ipairs({ items.Changer, items.ConfigsButton }) do
                if it and it.Instance then it.Instance.Visible = false end
            end
        end
        -- separate pills (each with its own background), the highlight slides between them
        local bar = new("Frame", { Name = "TempestSubBar", BackgroundTransparency = 1, Position = UDim2.fromOffset(225, 13), Size = UDim2.fromOffset(10, 39),
            ZIndex = 6 }, main)
        local ind = new("Frame", { Name = "Indicator", BackgroundColor3 = Color3.fromRGB(36, 70, 128), Position = UDim2.fromOffset(0, 4), Size = UDim2.fromOffset(10, 31),
            ZIndex = 7 }, bar)
        corner(ind, 8)
        new("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(46, 86, 152), Color3.fromRGB(26, 52, 101)), Rotation = 90 }, ind)
        new("UIStroke", { Color = BLUE, Transparency = 0.45, Thickness = 1 }, ind)
        local under = new("Frame", { BackgroundColor3 = BLUE, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0),
            Size = UDim2.new(0.55, 0, 0, 2), ZIndex = 8 }, ind)
        corner(under, 2)
        local pills, pillBg, lastTab, lastSub = {}, {}, nil, nil
        local function placeIndicator(sub, instant)
            local p = pills[sub]
            if not p then return end
            local goal = { Position = UDim2.fromOffset(p.Position.X.Offset, 4), Size = UDim2.fromOffset(p.Size.X.Offset, 31) }
            for s2, bg2 in pairs(pillBg) do bg2.Visible = s2 ~= sub end
            if instant then ind.Position, ind.Size = goal.Position, goal.Size
            else TS:Create(ind, TweenInfo.new(0.25, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), goal):Play() end
            for s, b in pairs(pills) do
                b.Label.TextColor3 = s == sub and Color3.new(1, 1, 1) or Color3.fromRGB(127, 138, 166)
                b.Dot.BackgroundColor3 = s == sub and Color3.new(1, 1, 1) or Color3.fromRGB(42, 53, 80)
            end
        end
        local function rebuild(tab)
            for _, b in pairs(pills) do b:Destroy() end
            for _, bg2 in pairs(pillBg) do bg2:Destroy() end
            table.clear(pills)
            table.clear(pillBg)
            local x = 0
            for _, sub in ipairs(tab.SubSections or {}) do
                local tw = TextService:GetTextSize(sub.Name, 14, Enum.Font.GothamMedium, Vector2.new(1000, 40)).X
                local w = math.ceil(tw) + 46
                local bg = new("Frame", { Name = "PillBg", BackgroundColor3 = NAVY_EL, Position = UDim2.fromOffset(x, 4), Size = UDim2.fromOffset(w, 31), ZIndex = 6 }, bar)
                corner(bg, 8)
                new("UIStroke", { Color = Color3.fromRGB(32, 41, 62), Thickness = 1 }, bg)
                local b = new("TextButton", { AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.fromOffset(x, 4), Size = UDim2.fromOffset(w, 31),
                    Text = "", ZIndex = 9 }, bar)
                local dot = new("Frame", { Name = "Dot", BackgroundColor3 = Color3.fromRGB(42, 53, 80), AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 14, 0.5, 0), Size = UDim2.fromOffset(6, 6), ZIndex = 10 }, b)
                corner(dot, 3)
                local lbl = new("TextLabel", { Name = "Label", BackgroundTransparency = 1, Position = UDim2.fromOffset(28, 0), Size = UDim2.new(1, -36, 1, 0),
                    Font = Enum.Font.GothamMedium, TextSize = 14, Text = sub.Name, TextXAlignment = Enum.TextXAlignment.Left,
                    TextColor3 = Color3.fromRGB(127, 138, 166), ZIndex = 10 }, b)
                pillBg[sub] = bg
                b.MouseButton1Click:Connect(function() pcall(function() tab:ShowSub(sub) end) end)
                b.MouseEnter:Connect(function() if W.CurrentSub ~= sub then lbl.TextColor3 = Color3.fromRGB(198, 210, 236) end end)
                b.MouseLeave:Connect(function() if W.CurrentSub ~= sub then lbl.TextColor3 = Color3.fromRGB(127, 138, 166) end end)
                pills[sub] = b
                x += w + 8
            end
            bar.Size = UDim2.fromOffset(math.max(x - 8, 10), 39)
        end

        -- 3. glow line on top of every section, and a fading rule after every section title
        local decorated = setmetatable({}, { __mode = "k" })
        local rules = {}
        local function decorateSections()
            -- titles measure 0 wide until their tab is shown, so keep the rules lined up
            for _, r in ipairs(rules) do
                local rule, l, f = r[1], r[2], r[3]
                local tx = l.TextBounds.X
                if tx > 0 then
                    rule.Position = UDim2.new(0, tx + 10, 0.5, 0)
                    rule.Size = UDim2.new(0, math.max(40, f.AbsoluteSize.X - tx - 14), 0, 1)
                    rule.Visible = true
                else
                    rule.Visible = false
                end
            end
            for _, tab in ipairs(W.Tabs or {}) do
                for _, sub in ipairs(tab.SubSections or {}) do
                    for _, col in ipairs(sub.Columns or {}) do
                        for _, sec in ipairs(col.Sections or {}) do
                            if not decorated[sec] and sec.Frame and sec.Label then
                                decorated[sec] = true
                                local f, l = sec.Frame.Instance, sec.Label.Instance
                                local top = new("Frame", { Name = "TempestGlow", BackgroundColor3 = BLUE, BorderSizePixel = 0, Position = UDim2.fromOffset(18, 0),
                                    Size = UDim2.new(1, -36, 0, 1), ZIndex = f.ZIndex + 3 }, f)
                                fadeLine(top, 0.35)
                                local rule = new("Frame", { Name = "TempestRule", BackgroundColor3 = Color3.fromRGB(43, 62, 104), BorderSizePixel = 0,
                                    Position = UDim2.new(0, l.TextBounds.X + 10, 0.5, 0), Size = UDim2.new(0, math.max(40, f.AbsoluteSize.X - l.TextBounds.X - 14), 0, 1),
                                    ZIndex = l.ZIndex }, l)
                                new("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }) }, rule)
                                table.insert(rules, { rule, l, f })
                            end
                        end
                    end
                end
            end
        end

        -- 4. faint grid behind the window
        local holder = Ev.Holder.Instance
        local grid = new("Frame", { Name = "TempestGrid", BackgroundTransparency = 1, AnchorPoint = main.AnchorPoint, ZIndex = 0,
            Size = UDim2.fromOffset(main.Size.X.Offset + 360, main.Size.Y.Offset + 300) }, holder)
        do
            local gw, gh = grid.Size.X.Offset, grid.Size.Y.Offset
            local function alphaAt(x, y)
                local dx, dy = (x - gw / 2) / (gw / 2), (y - gh / 2) / (gh / 2)
                return math.clamp(1 - math.sqrt(dx * dx + dy * dy), 0, 1)
            end
            for x = 0, gw, 44 do
                local a = alphaAt(x, gh / 2)
                if a > 0.05 then
                    local ln = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1 - 0.045 * a, BorderSizePixel = 0,
                        Position = UDim2.fromOffset(x, 0), Size = UDim2.new(0, 1, 1, 0), ZIndex = 0 }, grid)
                    fadeLine(ln, 0)
                    ln:FindFirstChildOfClass("UIGradient").Rotation = 90
                end
            end
            for y = 0, gh, 44 do
                local a = alphaAt(gw / 2, y)
                if a > 0.05 then
                    local ln = new("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1 - 0.045 * a, BorderSizePixel = 0,
                        Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 1), ZIndex = 0 }, grid)
                    fadeLine(ln, 0)
                end
            end
        end

        -- 5. sidebar footer: connected + menu key
        local side = items.TabsHolder.Instance
        local foot = new("Frame", { Name = "TempestFooter", BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0),
            Size = UDim2.new(1, 0, 0, 38), ZIndex = 5 }, side)
        new("Frame", { BackgroundColor3 = Color3.fromRGB(28, 35, 54), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), ZIndex = 5 }, foot)
        local dot = new("Frame", { BackgroundColor3 = Color3.fromRGB(61, 220, 132), Position = UDim2.new(0, 16, 0.5, -3), Size = UDim2.fromOffset(7, 7), ZIndex = 6 }, foot)
        corner(dot, 4)
        new("UIStroke", { Color = Color3.fromRGB(61, 220, 132), Transparency = 0.6, Thickness = 2 }, dot)
        new("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(30, 0), Size = UDim2.new(0.5, 0, 1, 0), Font = Enum.Font.Gotham, TextSize = 12,
            TextColor3 = Color3.fromRGB(96, 108, 136), TextXAlignment = Enum.TextXAlignment.Left, Text = "connected", ZIndex = 6 }, foot)
        local keyLbl = new("TextLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 0), Size = UDim2.new(0.5, 0, 1, 0),
            Font = Enum.Font.Gotham, TextSize = 12, RichText = true, TextColor3 = Color3.fromRGB(96, 108, 136), TextXAlignment = Enum.TextXAlignment.Right,
            Text = "", ZIndex = 6 }, foot)

        local spin, secAcc = 0, 1
        hook(RS.RenderStepped, function(dt)
            spin = (spin + dt * 72) % 360
            sg.Rotation = spin
            hideStock()
            grid.Position = main.Position
            grid.Visible = main.Visible
            keyLbl.Text = 'menu <font color="#7F8AA6"><b>' .. tostring(Ev.MenuKeybind and Ev.MenuKeybind.Name or "RightControl") .. "</b></font>"
            local tab = W.SelectedTab
            if tab ~= lastTab then
                lastTab = tab
                if tab then rebuild(tab) end
                lastSub = nil
            end
            if W.CurrentSub ~= lastSub then
                placeIndicator(W.CurrentSub, lastSub == nil)
                lastSub = W.CurrentSub
            end
            secAcc += dt
            if secAcc > 0.5 then secAcc = 0 pcall(decorateSections) end
        end)
    end

    function K:CreateWindow(o)
        -- Tempest colours: navy panels + Tempest blue
        local NAVY = { Background = Color3.fromRGB(13, 16, 24), Sidebar = Color3.fromRGB(11, 14, 21), Section = Color3.fromRGB(17, 21, 31),
            Element = Color3.fromRGB(24, 30, 44), ElementAlt = Color3.fromRGB(21, 26, 38), Selected = Color3.fromRGB(20, 25, 37),
            Line = Color3.fromRGB(30, 37, 54), Text = Color3.fromRGB(235, 241, 255), DimText = Color3.fromRGB(96, 108, 136) }
        for k, v in pairs(NAVY) do Ev:SetThemeColor(k, v) end
        Ev:SetAccent(Color3.fromRGB(61, 139, 255))
        Ev.WindowWidth, Ev.WindowHeight = o.Width or 860, o.Height or 560
        pcall(function()
            if isfile and isfile(o.LogoFile) and getcustomasset then K.logo = getcustomasset(o.LogoFile) end
        end)
        local W = Ev:Window({ Name = "Tempest", Icon = K.logo or "tornado" })
        K.EvWindow = W
        task.spawn(function() local ok, err = pcall(K.Decorate, W) if not ok then warn("Tempest decorate: " .. tostring(err)) end end)
        pcall(function() W:Watermark() end)
        -- "Tempest" in alternating white / blue letters, sidebar and watermark
        local rich = '<font color="#FFFFFF">T</font><font color="#3D8BFF">e</font><font color="#FFFFFF">m</font><font color="#3D8BFF">p</font>'
            .. '<font color="#FFFFFF">e</font><font color="#3D8BFF">s</font><font color="#FFFFFF">t</font>'
        task.delay(0.2, function()
            pcall(function()
                for _, d in ipairs(Ev.Holder.Instance:GetDescendants()) do
                    if d:IsA("TextLabel") and d.Text == "Tempest" then d.RichText = true d.Text = rich end
                end
            end)
        end)
        local first = true
        local Win = {}
        function Win:AddTab(name, icon)
            local tab = W:Tab({ Name = name, Icon = ICONS[icon] or ICONS[name] or "circle" })
            local firstSub = true
            local T = {}
            function T:AddSubTab(sname, oneColumn)
                local sub = tab:SubSection({ Name = sname, Default = firstSub, OneColumn = oneColumn })
                firstSub = false
                return wrapSub(sub)
            end
            first = false
            return T
        end
        return Win
    end

    -- configs: every option's value saved as JSON in Tempest/configs/<name>.json
    local HttpService = game:GetService("HttpService")
    local DIR = "Tempest/configs"
    local function ensureDir()
        pcall(function()
            if not isfolder("Tempest") then makefolder("Tempest") end
            if not isfolder(DIR) then makefolder(DIR) end
        end)
    end
    function K:SaveConfig(name)
        ensureDir()
        local data = {}
        for id, o in pairs(Options) do
            local v = o.Value
            if o.Type == "Dropdown" and o.Multi then v = toList(v) end
            if o.Type == "ColorPicker" and typeof(v) == "Color3" then v = { v.R, v.G, v.B } end
            if o.Type ~= "KeyPicker" and (type(v) ~= "userdata") then data[id] = { o.Type, v } end
        end
        return pcall(writefile, DIR .. "/" .. name .. ".json", HttpService:JSONEncode(data))
    end
    function K:LoadConfig(name)
        local ok, data = pcall(function() return HttpService:JSONDecode(readfile(DIR .. "/" .. name .. ".json")) end)
        if not ok or type(data) ~= "table" then return false end
        for id, e in pairs(data) do
            local o = Options[id]
            if o and o.SetValue and o.Type == e[1] then
                local v = e[2]
                if o.Type == "ColorPicker" and type(v) == "table" then v = Color3.new(v[1], v[2], v[3]) end
                pcall(o.SetValue, o, v)
            end
        end
        return true
    end
    function K:ListConfigs()
        local out = {}
        pcall(function()
            ensureDir()
            for _, f in ipairs(listfiles(DIR)) do
                local n = tostring(f):match("([^/\\]+)%.json$")
                if n then table.insert(out, n) end
            end
        end)
        table.sort(out)
        return out
    end
    function K:DeleteConfig(name) return pcall(delfile, DIR .. "/" .. name .. ".json") end
    function K:SetAutoload(name)
        ensureDir()
        pcall(writefile, "Tempest/autoload.txt", name or "")
    end
    function K:GetAutoload()
        local n = ""
        pcall(function() if isfile("Tempest/autoload.txt") then n = readfile("Tempest/autoload.txt") end end)
        return n
    end
    return K
end)(EvLibrary)

