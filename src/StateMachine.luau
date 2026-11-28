--[[
	StateMachine

	A finite state machine with named events, enter/exit hooks and a Changed signal.

		local door = StateMachine.new({
			initial = "Closed",
			events = {
				Open = { from = "Closed", to = "Opened" },
				Close = { from = "Opened", to = "Closed" },
				Lock = { from = "Closed", to = "Locked" },
				Unlock = { from = "Locked", to = "Closed" },
				Break = { from = "*", to = "Broken" },
			},
			states = {
				Opened = { enter = function() print("creak") end },
			},
		})

		door:Fire("Open") --> true
		door:Fire("Unlock") --> false, 'event "Unlock" is not allowed from state "Opened"'
]]

local Signal = require("./Signal")

export type EventDefinition = {
	from: string | { string }, -- "*" allows any state
	to: string,
}

export type StateHooks = {
	enter: ((from: string, event: string, ...any) -> ())?,
	exit: ((to: string, event: string, ...any) -> ())?,
}

export type StateMachineOptions = {
	initial: string,
	events: { [string]: EventDefinition },
	states: { [string]: StateHooks }?,
}

local StateMachine = {}
StateMachine.__index = StateMachine

--[[
	Creates a machine in `options.initial`. The initial state's `enter` hook is not called.
]]
function StateMachine.new(options: StateMachineOptions)
	assert(type(options) == "table", "StateMachine.new expects an options table")
	assert(type(options.initial) == "string", "StateMachine.new: initial must be a state name")
	assert(type(options.events) == "table", "StateMachine.new: events must be a table")

	local events = {}
	for name, def in options.events do
		assert(type(def.to) == "string", `StateMachine.new: event "{name}" needs a "to" state`)
		local from = {}
		local anyState = false
		if def.from == "*" then
			anyState = true
		elseif type(def.from) == "string" then
			from[def.from] = true
		elseif type(def.from) == "table" then
			for _, state in def.from do
				from[state] = true
			end
		else
			error(`StateMachine.new: event "{name}" needs a "from" state, list of states or "*"`)
		end
		events[name] = { from = from, any = anyState, to = def.to }
	end

	return setmetatable({
		State = options.initial,
		--[[ Fires (newState, oldState, event, ...args) after every transition. ]]
		Changed = Signal.new(),
		_events = events,
		_hooks = options.states or {},
		_transitioning = false,
	}, StateMachine)
end

--[[
	True if the machine is in `state`.
]]
function StateMachine:Is(state: string): boolean
	return self.State == state
end

--[[
	True if `event` may fire from the current state.
]]
function StateMachine:Can(event: string): boolean
	local def = self._events[event]
	return def ~= nil and (def.any or def.from[self.State] == true)
end

--[[
	Events that may fire from the current state, sorted.
]]
function StateMachine:AvailableEvents(): { string }
	local list = {}
	for name in self._events do
		if self:Can(name) then
			table.insert(list, name)
		end
	end
	table.sort(list)
	return list
end

--[[
	Fires `event`, passing extra arguments to the hooks and Changed listeners.
	Returns `true`, or `false, reason` if the event is unknown or not allowed.
	Order: old state's exit -> State updated -> new state's enter -> Changed.
	Firing from inside a hook is an error (it would interleave two transitions).
]]
function StateMachine:Fire(event: string, ...: any): (boolean, string?)
	local def = self._events[event]
	if not def then
		return false, `unknown event "{event}"`
	end
	if not (def.any or def.from[self.State]) then
		return false, `event "{event}" is not allowed from state "{self.State}"`
	end
	assert(not self._transitioning, `StateMachine: cannot fire "{event}" during another transition`)

	local from, to = self.State, def.to
	self._transitioning = true
	local ok, err = pcall(function(...)
		local exitHook = self._hooks[from] and self._hooks[from].exit
		if exitHook then
			exitHook(to, event, ...)
		end
		self.State = to
		local enterHook = self._hooks[to] and self._hooks[to].enter
		if enterHook then
			enterHook(from, event, ...)
		end
	end, ...)
	self._transitioning = false
	if not ok then
		error(err, 0)
	end

	self.Changed:Fire(to, from, event, ...)
	return true, nil
end

function StateMachine:Destroy()
	self.Changed:Destroy()
end

return StateMachine
