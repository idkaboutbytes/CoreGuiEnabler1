--!strict
--[=[
	Key-based CoreGui enabler (singleton). Disable a CoreGui by an arbitrary key;
	it stays disabled until **every** key that disabled it has re-enabled it, so
	independent systems can hide the same CoreGui without stomping each other.

	```lua
	const CoreGuiEnabler = require(Packages.CoreGuiEnabler)

	-- Disable the backpack for 5 seconds.
	const enable = CoreGuiEnabler:Disable(newproxy(), Enum.CoreGuiType.Backpack)
	task.delay(5, enable)
	```

	A state exists for every `Enum.CoreGuiType`. `Enum.CoreGuiType.All` cascades
	to the rest under a shared internal key. Register your own toggles with
	`AddState` if you need to gate non-CoreGui UI the same way.

	@class CoreGuiEnabler
]=]

--> Services
const StarterGui = game:GetService("StarterGui")

--> Packages
const Signal = require("./roblox_packages/Signal")

--> Types
type State = {
	enabled: boolean,
	onChanged: (isEnabled: boolean) -> (),
	-- Optional value so a key can be cleared with `nil` (release) under strict.
	disabledBy: { [any]: true? },
}

--> Constants
-- Internal key the `All` state uses to disable/enable every other CoreGuiType,
-- kept separate from caller keys so it can't clash with them.
const ALL_TOKEN = newproxy(false)

const CoreGuiEnabler = {}
CoreGuiEnabler.__index = CoreGuiEnabler

export type CoreGuiEnabler = typeof(setmetatable(
	{} :: {
		_states: { [any]: State },
		-- Fires `(coreGuiState, isEnabled)` whenever a state flips.
		Changed: Signal.Class,
	},
	CoreGuiEnabler
))

function CoreGuiEnabler.new(): CoreGuiEnabler
	const self = setmetatable({}, CoreGuiEnabler) :: CoreGuiEnabler

	self._states = {}
	self.Changed = Signal.new()

	-- One state per CoreGuiType that just flips SetCoreGuiEnabled.
	for _, coreGuiType in Enum.CoreGuiType:GetEnumItems() do
		if coreGuiType == Enum.CoreGuiType.All then
			continue
		end

		self:AddState(coreGuiType, function(isEnabled: boolean)
			StarterGui:SetCoreGuiEnabled(coreGuiType, isEnabled)
		end)
	end

	-- `All` cascades to every other CoreGuiType under one shared internal key.
	self:AddState(Enum.CoreGuiType.All, function(isEnabled: boolean)
		for _, coreGuiType in Enum.CoreGuiType:GetEnumItems() do
			if coreGuiType == Enum.CoreGuiType.All then
				continue
			end

			if isEnabled then
				self:Enable(ALL_TOKEN, coreGuiType)
			else
				self:Disable(ALL_TOKEN, coreGuiType)
			end
		end
	end)

	return self
end

--[=[
	Registers a new toggleable state. `onChanged` runs whenever the state flips
	between enabled and disabled.

	@within CoreGuiEnabler
	@param coreGuiState any -- usually a CoreGuiType, but any key works
	@param onChanged (isEnabled: boolean) -> ()
]=]
function CoreGuiEnabler.AddState(self: CoreGuiEnabler, coreGuiState: any, onChanged: (isEnabled: boolean) -> ())
	assert(coreGuiState ~= nil, "Bad coreGuiState")
	assert(self._states[coreGuiState] == nil, "state already exists")

	self._states[coreGuiState] = {
		enabled = true,
		onChanged = onChanged,
		disabledBy = {},
	}
end

--[=[
	Returns whether the state is currently enabled (i.e. no keys are disabling it).

	@within CoreGuiEnabler
	@param coreGuiState any
	@return boolean
]=]
function CoreGuiEnabler.IsEnabled(self: CoreGuiEnabler, coreGuiState: any): boolean
	const data = self._states[coreGuiState]
	assert(data, `[CoreGuiEnabler] state '{tostring(coreGuiState)}' does not exist`)

	return next(data.disabledBy) == nil
end

--[=[
	Disables the state for the given key. Additive: the state stays disabled
	until every key that disabled it has re-enabled it.

	@within CoreGuiEnabler
	@param key any
	@param coreGuiState any
	@return () -> () -- call to re-enable this key
]=]
function CoreGuiEnabler.Disable(self: CoreGuiEnabler, key: any, coreGuiState: any): () -> ()
	assert(key ~= nil, "Bad key")

	self:_setDisabledBy(coreGuiState, key, true)

	return function()
		self:Enable(key, coreGuiState)
	end
end

--[=[
	Releases the given key's disable on the state.

	@within CoreGuiEnabler
	@param key any
	@param coreGuiState any
]=]
function CoreGuiEnabler.Enable(self: CoreGuiEnabler, key: any, coreGuiState: any)
	assert(key ~= nil, "Bad key")

	self:_setDisabledBy(coreGuiState, key, nil)
end

function CoreGuiEnabler._setDisabledBy(self: CoreGuiEnabler, coreGuiState: any, key: any, value: true?)
	const data = self._states[coreGuiState]
	assert(data, `[CoreGuiEnabler] state '{tostring(coreGuiState)}' does not exist`)

	data.disabledBy[key] = value

	const isEnabled = next(data.disabledBy) == nil
	if data.enabled ~= isEnabled then
		data.enabled = isEnabled
		data.onChanged(isEnabled)
		self.Changed:Fire(coreGuiState, isEnabled)
	end
end

function CoreGuiEnabler.Destroy(self: CoreGuiEnabler)
	self.Changed:DisconnectAll()

	-- Reset every state back to enabled so no CoreGui is left disabled by us.
	for _, data in self._states do
		if not data.enabled then
			data.enabled = true
			data.onChanged(true)
		end
	end

	table.clear(self)
	setmetatable(self, nil)
end

return CoreGuiEnabler.new()
