--!strict

local TweenService = game:GetService("TweenService")

local SettingsStore = require(script.Parent.Parent.Parent.Controllers.SettingsStore)
local Theme = require(script.Parent.Parent.Theme)

local NotificationQueue = {}

type QueueEntry = {
	Id: number,
	Text: string,
	Count: number,
	Ok: boolean,
	Frame: Frame,
	Label: TextLabel,
}

local MAX_VISIBLE = 3
local entries: { QueueEntry } = {}
local host: Frame? = nil
local nextId = 1

local function layoutEntries()
	for i, entry in ipairs(entries) do
		local targetY = -(i - 1) * 58
		local target = UDim2.new(1, 0, 1, targetY)
		if SettingsStore.Get().ReduceMotion then
			entry.Frame.Position = target
		else
			TweenService:Create(
				entry.Frame,
				TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
				{ Position = target }
			):Play()
		end
	end
end

local function removeEntry(id: number)
	for i, entry in ipairs(entries) do
		if entry.Id == id then
			table.remove(entries, i)
			entry.Frame:Destroy()
			layoutEntries()
			return
		end
	end
end

function NotificationQueue.Mount(parent: Instance)
	local f = Instance.new("Frame")
	f.Name = "NotificationQueue"
	f.AnchorPoint = Vector2.new(1, 1)
	f.Size = UDim2.new(0, 420, 0, 180)
	f.Position = UDim2.new(1, -12, 1, -12)
	f.BackgroundTransparency = 1
	f.ZIndex = 55
	f.Parent = parent
	host = f
end

function NotificationQueue.Push(ok: boolean, message: string)
	if not host or message == "" then
		return
	end

	-- Consolidate identical active message
	for _, entry in ipairs(entries) do
		if entry.Text == message and entry.Ok == ok then
			entry.Count += 1
			entry.Label.Text = string.format("%s (x%d)", message, entry.Count)
			return
		end
	end

	while #entries >= MAX_VISIBLE do
		local oldest = table.remove(entries, #entries)
		if oldest then
			oldest.Frame:Destroy()
		end
	end

	local sem = Theme.GetSemantic()
	local accent = if ok then sem.Positive else sem.Danger
	local prefix = if ok then "[OK] " else "[!] "

	nextId += 1
	local myId = nextId

	local card = Theme.MakeOrnatePanel(host, UDim2.new(0, 420, 0, 50), UDim2.new(1, 30, 1, 0), Theme.BgCard, 0.02, true)
	card.AnchorPoint = Vector2.new(1, 1)
	card.ZIndex = 56
	local stroke = card:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = accent
	end

	local bar = Theme.MakeFrame(card, UDim2.new(0, 5, 1, -12), UDim2.new(0, 6, 0, 6), accent, 0)
	bar.ZIndex = 57
	Theme.Corner(bar, 3)

	local lbl = Theme.MakeLabel(
		card,
		prefix .. message,
		UDim2.new(1, -56, 1, -4),
		UDim2.new(0, 18, 0, 2),
		14,
		Theme.TextPrimary,
		true,
		Enum.TextXAlignment.Left,
		Theme.FontUI
	)
	lbl.ZIndex = 57

	local dismiss = Instance.new("TextButton")
	dismiss.Size = UDim2.new(0, 32, 0, 32)
	dismiss.Position = UDim2.new(1, -36, 0.5, -16)
	dismiss.BackgroundTransparency = 1
	dismiss.Text = "X"
	dismiss.TextSize = 14
	dismiss.TextColor3 = Theme.TextMuted
	dismiss.Font = Theme.FontUI
	dismiss.ZIndex = 58
	dismiss.Parent = card
	dismiss.MouseButton1Click:Connect(function()
		removeEntry(myId)
	end)

	table.insert(entries, 1, {
		Id = myId,
		Text = message,
		Count = 1,
		Ok = ok,
		Frame = card,
		Label = lbl,
	})
	layoutEntries()

	task.delay(3.6, function()
		removeEntry(myId)
	end)
end

return NotificationQueue
