--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(ReplicatedStorage.Shared.Util.Remotes)

export type ActionResult = {
	Ok: boolean,
	Message: string,
	Extra: any?,
	State: Types.ClientStateSnapshot,
}

local StateStore = {}

local remotes: Remotes.RemoteSet? = nil
local currentState: Types.ClientStateSnapshot? = nil
local listeners: { (Types.ClientStateSnapshot) -> () } = {}
local liveListeners: { (Types.LiveExpeditionTickPayload) -> () } = {}
local toastListeners: { (boolean, string) -> () } = {}

function StateStore.Init(): Types.ClientStateSnapshot
	local r = Remotes.WaitForRemotes()
	remotes = r

	r.StateUpdated.OnClientEvent:Connect(function(newState: Types.ClientStateSnapshot)
		currentState = newState
		for _, fn in ipairs(listeners) do
			fn(newState)
		end
	end)

	r.LiveExpeditionTick.OnClientEvent:Connect(function(payload: Types.LiveExpeditionTickPayload)
		for _, fn in ipairs(liveListeners) do
			fn(payload)
		end
	end)

	local initial = r.GetState:InvokeServer() :: Types.ClientStateSnapshot
	currentState = initial
	return initial
end

function StateStore.Get(): Types.ClientStateSnapshot
	return currentState :: Types.ClientStateSnapshot
end

function StateStore.Subscribe(fn: (Types.ClientStateSnapshot) -> ())
	table.insert(listeners, fn)
end

function StateStore.SubscribeLiveTick(fn: (Types.LiveExpeditionTickPayload) -> ())
	table.insert(liveListeners, fn)
end

function StateStore.SubscribeToast(fn: (boolean, string) -> ())
	table.insert(toastListeners, fn)
end

function StateStore.Notify(ok: boolean, message: string)
	if message == "" then
		return
	end
	for _, fn in ipairs(toastListeners) do
		fn(ok, message)
	end
end

function StateStore.Dispatch(action: string, payload: any?): ActionResult?
	if not remotes then
		return nil
	end
	local res = remotes.DispatchAction:InvokeServer(action, payload or {}) :: ActionResult
	if res and res.State then
		currentState = res.State
		for _, fn in ipairs(listeners) do
			fn(res.State)
		end
	end
	if res and res.Message and res.Message ~= "" then
		StateStore.Notify(res.Ok, res.Message)
	end
	return res
end

return StateStore
