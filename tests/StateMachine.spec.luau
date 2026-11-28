local h = require("./harness")
local describe, it, expect = h.describe, h.it, h.expect

local StateMachine = require("../src/StateMachine")

local function door(hooks: any?)
	return StateMachine.new({
		initial = "Closed",
		events = {
			Open = { from = "Closed", to = "Opened" },
			Close = { from = "Opened", to = "Closed" },
			Lock = { from = "Closed", to = "Locked" },
			Unlock = { from = "Locked", to = "Closed" },
			Kick = { from = { "Closed", "Locked" }, to = "Opened" },
			Break = { from = "*", to = "Broken" },
		},
		states = hooks,
	})
end

describe("StateMachine", function()
	it("starts in the initial state", function()
		local sm = door()
		expect(sm.State).toBe("Closed")
		expect(sm:Is("Closed")).toBe(true)
	end)

	it("transitions on allowed events", function()
		local sm = door()
		expect((sm:Fire("Open"))).toBe(true)
		expect(sm.State).toBe("Opened")
	end)

	it("refuses disallowed and unknown events without changing state", function()
		local sm = door()
		local ok, reason = sm:Fire("Unlock")
		expect(ok).toBe(false)
		expect(reason).toBe('event "Unlock" is not allowed from state "Closed"')
		local ok2, reason2 = sm:Fire("Fly")
		expect(ok2).toBe(false)
		expect(reason2).toBe('unknown event "Fly"')
		expect(sm.State).toBe("Closed")
	end)

	it("supports lists of from-states and wildcard", function()
		local sm = door()
		sm:Fire("Lock")
		expect(sm:Can("Kick")).toBe(true)
		sm:Fire("Kick")
		expect(sm.State).toBe("Opened")
		expect(sm:Can("Break")).toBe(true)
		sm:Fire("Break")
		expect(sm.State).toBe("Broken")
		expect(sm:AvailableEvents()).toEqual({ "Break" })
	end)

	it("runs exit then enter hooks with arguments, then Changed", function()
		local order = {}
		local sm = door({
			Closed = {
				exit = function(to, event, who)
					table.insert(order, `exit Closed -> {to} via {event} by {who}`)
				end,
			},
			Opened = {
				enter = function(from, event, who)
					table.insert(order, `enter Opened from {from} via {event} by {who}`)
				end,
			},
		})
		sm.Changed:Connect(function(new, old, event, who)
			table.insert(order, `changed {old} -> {new} ({event}, {who})`)
		end)
		sm:Fire("Open", "Sam")
		expect(order).toEqual({
			"exit Closed -> Opened via Open by Sam",
			"enter Opened from Closed via Open by Sam",
			"changed Closed -> Opened (Open, Sam)",
		})
	end)

	it("errors when firing from inside a hook", function()
		local sm
		sm = door({
			Opened = {
				enter = function()
					sm:Fire("Close")
				end,
			},
		})
		expect(function()
			sm:Fire("Open")
		end).toThrow("during another transition")
		-- The machine is usable again afterwards.
		expect((sm:Fire("Close"))).toBe(true)
	end)

	it("Changed handlers may fire the next event", function()
		local sm = door()
		sm.Changed:Once(function(new)
			if new == "Opened" then
				sm:Fire("Close")
			end
		end)
		sm:Fire("Open")
		expect(sm.State).toBe("Closed")
	end)

	it("validates its definition", function()
		expect(function()
			StateMachine.new({ initial = "A", events = { Go = { from = "A" } :: any } })
		end).toThrow('needs a "to" state')
		expect(function()
			StateMachine.new({ initial = "A", events = { Go = { to = "B" } :: any } })
		end).toThrow('needs a "from"')
	end)
end)

return nil
