--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FOLDER_NAME = "GuildRemotes"

export type RemoteSet = {
	GetState: RemoteFunction,
	DispatchAction: RemoteFunction,
	StateUpdated: RemoteEvent,
	LiveExpeditionTick: RemoteEvent,
}

local Remotes = {}

function Remotes.CreateRemotes(): RemoteSet
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage

	local getState = Instance.new("RemoteFunction")
	getState.Name = "GetState"
	getState.Parent = folder

	local dispatchAction = Instance.new("RemoteFunction")
	dispatchAction.Name = "DispatchAction"
	dispatchAction.Parent = folder

	local stateUpdated = Instance.new("RemoteEvent")
	stateUpdated.Name = "StateUpdated"
	stateUpdated.Parent = folder

	local liveTick = Instance.new("RemoteEvent")
	liveTick.Name = "LiveExpeditionTick"
	liveTick.Parent = folder

	return {
		GetState = getState,
		DispatchAction = dispatchAction,
		StateUpdated = stateUpdated,
		LiveExpeditionTick = liveTick,
	}
end

function Remotes.WaitForRemotes(): RemoteSet
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	return {
		GetState = folder:WaitForChild("GetState") :: RemoteFunction,
		DispatchAction = folder:WaitForChild("DispatchAction") :: RemoteFunction,
		StateUpdated = folder:WaitForChild("StateUpdated") :: RemoteEvent,
		LiveExpeditionTick = folder:WaitForChild("LiveExpeditionTick") :: RemoteEvent,
	}
end

return Remotes
