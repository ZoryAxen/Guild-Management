--!strict

local UserInputService = game:GetService("UserInputService")

export type InputDevice = "Keyboard" | "GamepadXbox" | "GamepadPS" | "Touch"

local InputPromptService = {}

local activeDevice: InputDevice = "Keyboard"
local listeners: { (InputDevice) -> () } = {}
local initialized = false

local PROMPTS: { [string]: { [InputDevice]: string } } = {
	AdvanceDay = {
		Keyboard = "[Space]",
		GamepadXbox = "[Y]",
		GamepadPS = "[Tri]",
		Touch = "[Tap]",
	},
	PrevTab = {
		Keyboard = "[Q]",
		GamepadXbox = "[LB]",
		GamepadPS = "[L1]",
		Touch = "",
	},
	NextTab = {
		Keyboard = "[E]",
		GamepadXbox = "[RB]",
		GamepadPS = "[R1]",
		Touch = "",
	},
	Back = {
		Keyboard = "[Esc]",
		GamepadXbox = "[B]",
		GamepadPS = "[O]",
		Touch = "[Close]",
	},
	Settings = {
		Keyboard = "[Tab]",
		GamepadXbox = "[Menu]",
		GamepadPS = "[Opt]",
		Touch = "[Cfg]",
	},
}

local function detectDevice(inputType: Enum.UserInputType): InputDevice?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif inputType == Enum.UserInputType.Keyboard or inputType == Enum.UserInputType.MouseButton1 or inputType == Enum.UserInputType.MouseMovement then
		return "Keyboard"
	elseif string.find(inputType.Name, "Gamepad") then
		local ok, str = pcall(function()
			return UserInputService:GetStringForKeyCode(Enum.KeyCode.ButtonA)
		end)
		if ok and str == "ButtonCross" then
			return "GamepadPS"
		end
		return "GamepadXbox"
	end
	return nil
end

function InputPromptService.Init()
	if initialized then
		return
	end
	initialized = true
	local initial = detectDevice(UserInputService:GetLastInputType())
	if initial then
		activeDevice = initial
	end
	UserInputService.LastInputTypeChanged:Connect(function(lastType)
		local detected = detectDevice(lastType)
		if detected and detected ~= activeDevice then
			activeDevice = detected
			for _, fn in ipairs(listeners) do
				fn(activeDevice)
			end
		end
	end)
end

function InputPromptService.GetDevice(): InputDevice
	return activeDevice
end

function InputPromptService.GetPrompt(actionName: string): string
	local map = PROMPTS[actionName]
	if not map then
		return ""
	end
	return map[activeDevice] or ""
end

function InputPromptService.Subscribe(fn: (InputDevice) -> ())
	table.insert(listeners, fn)
end

return InputPromptService
