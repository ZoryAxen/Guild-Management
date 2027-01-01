--!strict

local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SettingsStore = require(script.Parent.Parent.Parent.Controllers.SettingsStore)
local Theme = require(script.Parent.Parent.Theme)

local TooltipController = {}

local tooltipFrame: Frame? = nil
local titleLabel: TextLabel? = nil
local subLabel: TextLabel? = nil
local bodyLabel: TextLabel? = nil
local activeToken = 0

function TooltipController.Mount(screenGui: ScreenGui)
	local f = Theme.MakeFrame(screenGui, UDim2.new(0, 296, 0, 0), UDim2.new(0, 0, 0, 0), Theme.SlateVellum, 0.02)
	f.Name = "Tooltip"
	f.AutomaticSize = Enum.AutomaticSize.Y
	f.Visible = false
	f.ZIndex = 70
	Theme.Corner(f, Theme.RadiusCard)
	Theme.Stroke(f, Theme.BorderGold, 1.2)
	Theme.Padding(f, 12, 10)

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 3)
	layout.Parent = f

	local t = Theme.MakeLabel(f, "", UDim2.new(1, 0, 0, 0), nil, 15, Theme.Gold, true, Enum.TextXAlignment.Left, Theme.FontDisplay)
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.LayoutOrder = 1
	t.ZIndex = 71

	local s = Theme.MakeLabel(f, "", UDim2.new(1, 0, 0, 0), nil, 14, Theme.GoldMuted, true, Enum.TextXAlignment.Left, Theme.FontUI)
	s.AutomaticSize = Enum.AutomaticSize.Y
	s.LayoutOrder = 2
	s.ZIndex = 71

	local b = Theme.MakeLabel(f, "", UDim2.new(1, 0, 0, 0), nil, 14, Theme.TextSecondary, false, Enum.TextXAlignment.Left, Theme.FontBody)
	b.AutomaticSize = Enum.AutomaticSize.Y
	b.LayoutOrder = 3
	b.ZIndex = 71

	tooltipFrame = f
	titleLabel = t
	subLabel = s
	bodyLabel = b
end

local function positionNear(guiObj: GuiObject)
	if not tooltipFrame then
		return
	end
	local scale = math.max(0.5, SettingsStore.GetEffectiveScale())
	local cam = Workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1600, 900)
	local mouse = UserInputService:GetMouseLocation()
	local targetX = mouse.X / scale + 16
	local targetY = mouse.Y / scale + 16

	if guiObj.AbsolutePosition.X > 0 then
		-- Fallback clamp for gamepad focus when mouse isn't hovering target
		local maxW = vp.X / scale - 310
		local maxH = vp.Y / scale - 150
		targetX = math.clamp(targetX, 12, math.max(12, maxW))
		targetY = math.clamp(targetY, 12, math.max(12, maxH))
	end
	tooltipFrame.Position = UDim2.new(0, targetX, 0, targetY)
end

function TooltipController.Hide()
	activeToken += 1
	if tooltipFrame then
		tooltipFrame.Visible = false
	end
end

function TooltipController.Bind(target: GuiObject, title: string, body: string, subtitle: string?)
	local function showNow()
		if not tooltipFrame or not titleLabel or not subLabel or not bodyLabel then
			return
		end
		titleLabel.Text = title
		subLabel.Text = subtitle or ""
		subLabel.Visible = (subtitle ~= nil and subtitle ~= "")
		bodyLabel.Text = body
		positionNear(target)
		tooltipFrame.Visible = true
	end

	target.MouseEnter:Connect(function()
		activeToken += 1
		local myToken = activeToken
		task.delay(0.30, function()
			if activeToken == myToken and target.Parent ~= nil then
				showNow()
			end
		end)
	end)
	target.MouseLeave:Connect(TooltipController.Hide)
	target.SelectionGained:Connect(function()
		activeToken += 1
		showNow()
	end)
	target.SelectionLost:Connect(TooltipController.Hide)
	if target:IsA("GuiButton") then
		target.MouseButton1Click:Connect(TooltipController.Hide)
	end
end

return TooltipController
