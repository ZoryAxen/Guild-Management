--!strict

-- Layer 2 Client-Side Visual Regression Check (callable via Studio execute_luau)
-- Usage: require(game.StarterPlayer.StarterPlayerScripts.Client.Tests.UIRegressionCheck).RunAll()

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local UIRegressionCheck = {}

local BAD_TEXT_PATTERNS = { "Tnil", "NaN", "inf%%", "^nil$" }

local function isActuallyVisible(obj: GuiObject): boolean
	local cur: Instance? = obj
	while cur and cur:IsA("GuiBase2d") do
		if cur:IsA("GuiObject") and not cur.Visible then
			return false
		end
		cur = cur.Parent
	end
	return true
end

function UIRegressionCheck.RunAll(): { Ok: boolean, DefectCount: number, Defects: { string } }
	local defects: { string } = {}
	local player = Players.LocalPlayer
	local gui = player and player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("GuildmasterDashboard")
	if not gui then
		return { Ok = false, DefectCount = 1, Defects = { "GuildmasterDashboard ScreenGui not found." } }
	end

	local cam = Workspace.CurrentCamera
	local vp = if cam then cam.ViewportSize else Vector2.new(1600, 900)

	for _, desc in ipairs(gui:GetDescendants()) do
		if desc:IsA("TextLabel") or desc:IsA("TextButton") then
			if isActuallyVisible(desc) and #desc.Text > 0 then
				-- Check collapsed 0px-height text
				if desc.AbsoluteSize.Y < 10 or desc.AbsoluteSize.X < 6 then
					table.insert(defects, string.format("Collapsed text '%s' at %s (size %.0fx%.0f)", string.sub(desc.Text, 1, 24), desc:GetFullName(), desc.AbsoluteSize.X, desc.AbsoluteSize.Y))
				end
				-- Check bad formatting tokens (Tnil, NaN, nil)
				for _, pat in ipairs(BAD_TEXT_PATTERNS) do
					if string.find(desc.Text, pat) then
						table.insert(defects, string.format("Bad text token '%s' in '%s' at %s", pat, string.sub(desc.Text, 1, 40), desc:GetFullName()))
					end
				end
				-- Check completely off-screen labels (ignoring scrolled-out items inside ScrollingFrame)
				local inScroll = desc:FindFirstAncestorOfClass("ScrollingFrame") ~= nil
				if not inScroll then
					if desc.AbsolutePosition.X > vp.X + 40 or desc.AbsolutePosition.Y > vp.Y + 40 then
						table.insert(defects, string.format("Off-screen text '%s' at (%.0f, %.0f) vs vp (%.0f, %.0f)", string.sub(desc.Text, 1, 24), desc.AbsolutePosition.X, desc.AbsolutePosition.Y, vp.X, vp.Y))
					end
				end
			end
		end
	end

	return {
		Ok = (#defects == 0),
		DefectCount = #defects,
		Defects = defects,
	}
end

return UIRegressionCheck
