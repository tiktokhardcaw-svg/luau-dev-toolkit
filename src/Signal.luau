--[[
	Signal

	A lightweight event object with Roblox-style `Connect` / `Once` / `Wait`.

	- Handlers run in their own thread, so one handler may yield without
	  blocking the others.
	- A handler that errors is reported through `Signal.onError` and never
	  stops the remaining handlers.
	- Connecting or disconnecting while the signal fires is safe: a fire
	  always uses the handler list as it was when the fire started.
]]

local Task = require("./Task")

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
	Destroy: (self: Connection) -> (),
}

local Connection = {}
Connection.__index = Connection

local Signal = {}
Signal.__index = Signal

--[[
	Called with (message, traceback) when a handler errors.
	Replace it to route handler errors into your own logging.
]]
function Signal.onError(message: any, traceback: string)
	warn(`[Signal] handler error: {message}\n{traceback}`)
end

local function runHandler(fn: (...any) -> (), ...: any)
	-- xpcall keeps only the handler's first return value, so the traceback goes through an upvalue.
	local traceback = ""
	local ok, message = xpcall(fn, function(err)
		traceback = debug.traceback(nil, 2)
		return err
	end, ...)
	if not ok then
		Signal.onError(message, traceback)
	end
end

function Connection:Disconnect()
	if not self.Connected then
		return
	end
	self.Connected = false

	local list = self._signal._connections
	local index = table.find(list, self)
	if index then
		table.remove(list, index)
	end
end

Connection.Destroy = Connection.Disconnect

--[[
	Creates a new signal.
]]
function Signal.new()
	return setmetatable({
		_connections = {},
	}, Signal)
end

--[[
	Returns true if `value` is a Signal created by this module.
]]
function Signal.is(value: any): boolean
	return type(value) == "table" and getmetatable(value) == Signal
end

--[[
	Calls `fn` every time the signal fires. Returns a Connection.
]]
function Signal:Connect(fn: (...any) -> ()): Connection
	assert(type(fn) == "function", "Signal:Connect expects a function")

	local connection = setmetatable({
		Connected = true,
		_signal = self,
		_fn = fn,
	}, Connection)
	table.insert(self._connections, connection)
	return connection :: any
end

--[[
	Calls `fn` the next time the signal fires, then disconnects.
]]
function Signal:Once(fn: (...any) -> ()): Connection
	assert(type(fn) == "function", "Signal:Once expects a function")

	local connection
	connection = self:Connect(function(...)
		connection:Disconnect()
		fn(...)
	end)
	return connection
end

--[[
	Runs every connected handler immediately with the given arguments.
]]
function Signal:Fire(...: any)
	-- Snapshot so handlers that connect/disconnect mid-fire do not affect this fire.
	for _, connection in table.clone(self._connections) do
		if connection.Connected then
			Task.spawn(runHandler, connection._fn, ...)
		end
	end
end

--[[
	Like `Fire`, but handlers run at the next resumption point (`task.defer`).
]]
function Signal:FireDeferred(...: any)
	for _, connection in table.clone(self._connections) do
		if connection.Connected then
			Task.defer(function(...)
				if connection.Connected then
					runHandler(connection._fn, ...)
				end
			end, ...)
		end
	end
end

--[[
	Yields the current thread until the signal fires and returns the fired
	arguments. With `timeout` (seconds), returns nothing if it expires first.
]]
function Signal:Wait(timeout: number?): ...any
	local thread = coroutine.running()
	local timer: thread? = nil

	local connection = self:Once(function(...)
		if timer then
			Task.cancel(timer)
		end
		Task.spawn(thread, ...)
	end)

	if timeout then
		timer = Task.delay(timeout, function()
			if connection.Connected then
				connection:Disconnect()
				Task.spawn(thread)
			end
		end)
	end

	return coroutine.yield()
end

--[[
	Number of active connections.
]]
function Signal:ConnectionCount(): number
	return #self._connections
end

--[[
	Disconnects every handler.
]]
function Signal:DisconnectAll()
	for _, connection in table.clone(self._connections) do
		connection:Disconnect()
	end
end

Signal.Destroy = Signal.DisconnectAll

export type Signal = typeof(Signal.new())

return Signal
