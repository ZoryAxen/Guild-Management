--!strict

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local SettingsStore = require(script.Parent.Controllers.SettingsStore)
local InputPromptService = require(script.Parent.Controllers.InputPromptService)
local StateStore = require(script.Parent.Controllers.StateStore)
local AppShell = require(script.Parent.UI.AppShell)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local function disableCoreGuis()
	for _, guiType in ipairs({
		Enum.CoreGuiType.Backpack,
		Enum.CoreGuiType.Health,
		Enum.CoreGuiType.PlayerList,
		Enum.CoreGuiType.EmotesMenu,
	}) do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(guiType, false)
		end)
	end
end

pcall(disableCoreGuis)

SettingsStore.Init()
InputPromptService.Init()
local initialState = StateStore.Init()
AppShell.Mount(playerGui, initialState)
