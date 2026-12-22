-- OMP status widget: active OMP sessions and their summed tokens/s, read from
-- the per-session counters the omp-tps extension publishes into
-- <agent>/tps/<sessionId>.json. A missing, unreadable or broken counter means
-- "nothing published", never an error.

local function agent_dir()
	local dir = tern.getenv("PI_CODING_AGENT_DIR")
	if dir then
		dir = string.match(dir, "^%s*(.-)%s*$")
	end
	if not dir or dir == "" then
		local home = tern.getenv("HOME")
		if home then
			home = string.match(home, "^%s*(.-)%s*$")
		end
		if home and home ~= "" then
			dir = home .. "/.omp/agent"
		else
			dir = "/home/steimerbyte/.omp/agent"
		end
	end
	return dir
end

local TPS_DIR = agent_dir() .. "/tps"
local POLL_MS = 1000
local LIVE_WINDOW_MS = 120000
local LIVE_MIN_RATE = 5
local HISTORY_SAMPLES = 120
local MAX_COUNTER_BYTES = 4096
local TOP_SESSIONS = 5

local state = {
	count = 0,
	total = 0,
	top = {},
	stamp = "–",
	series = {},
}
local history = {}
local timer = nil
local stopped = false
local last_list_error = nil
local first_poll = true

local function round(x)
	return math.floor(x + 0.5)
end

local function read_counters(now_ms)
	local ok, entries = pcall(tern.fs.list, TPS_DIR)
	if not ok then
		-- A missing tps directory just means the extension never published.
		if tern.fs.exists(TPS_DIR) then
			local err = tostring(entries)
			if err ~= last_list_error then
				last_list_error = err
				tern.log.warn("omp-status: " .. err)
			end
		else
			last_list_error = nil
		end
		return 0, 0, {}
	end
	last_list_error = nil

	local count = 0
	local total = 0
	local live = {}
	for i = 1, #entries do
		local name = entries[i]
		if string.sub(name, -5) == ".json" then
			local rok, raw = pcall(tern.fs.read, TPS_DIR .. "/" .. name, MAX_COUNTER_BYTES)
			if rok then
				local dok, data = pcall(tern.json.decode, raw)
				if dok and type(data) == "table" then
					local rate = data.rate
					local ts = data.ts
					local session_id = data.sessionId
					if type(rate) == "number" and rate >= LIVE_MIN_RATE
						and type(ts) == "number" and (now_ms - ts) <= LIVE_WINDOW_MS
						and type(session_id) == "string" then
						count += 1
						total += rate
						live[#live + 1] = { id = string.sub(session_id, 1, 8), rate = rate }
					end
				end
			end
		end
	end

	table.sort(live, function(a, b)
		return a.rate > b.rate
	end)
	local top = {}
	for i = 1, math.min(TOP_SESSIONS, #live) do
		top[i] = live[i]
	end
	return count, total, top
end

local function poll()
	timer = nil
	if stopped then
		return
	end

	local started = tern.now()
	local now_sec = os.time()
	local count, total, top = read_counters(now_sec * 1000)

	state.count = count
	state.total = total
	state.top = top
	state.stamp = os.date("%H:%M:%S", now_sec)

	history[#history + 1] = total
	if #history > HISTORY_SAMPLES then
		table.remove(history, 1)
	end
	local peak = 0
	for i = 1, #history do
		if history[i] > peak then
			peak = history[i]
		end
	end
	if peak <= 0 then
		peak = 1
	end
	local series = table.create(#history)
	for i = 1, #history do
		series[i] = history[i] / peak
	end
	state.series = series

	if first_poll then
		first_poll = false
		tern.log.debug(string.format(
			"omp-status: first poll took %.1f ms (%d live sessions)",
			tern.now() - started, count
		))
	end

	tern.chrome.refresh()
	if not stopped then
		timer = tern.timer(POLL_MS, poll)
	end
end

tern.chrome.widget("omp", {
	name = "OMP Sessions & TPS",
	description = "Aktive OMP-Sessions und Summe der Tokens/s",
	icon = "app-omp",
	styles = { "text", "graph" },
	render = function()
		local count = state.count
		local total = state.total
		local rounded = round(total)
		local active = count > 0
		local tone = active and "ok" or "muted"
		local noun = count == 1 and "Session" or "Sessions"
		local title = string.format("%d laufende %s · %d t/s Summe", count, noun, rounded)
		if #title > 256 then
			title = string.sub(title, 1, 256)
		end

		local card
		if active then
			card = {
				{ heading = true, text = "OMP Sessions" },
				{ label = "Sessions", text = tostring(count) },
				{ label = "Tokens/s", text = string.format("%d t/s", rounded), tone = "ok" },
				{ label = "Stand", text = state.stamp },
				{ heading = true, text = "Top Sessions" },
			}
			for i = 1, #state.top do
				local session = state.top[i]
				card[#card + 1] = {
					label = session.id,
					text = string.format("%d t/s", round(session.rate)),
				}
			end
		else
			card = {
				{ heading = true, text = "OMP Sessions" },
				{ label = "Sessions", text = "0" },
				{ label = "Tokens/s", text = "–", tone = "muted" },
				{ label = "Stand", text = state.stamp },
				{ text = "Keine aktiven OMP-Sessions.", tone = "muted" },
			}
		end

		return {
			text = active and string.format("%d · %d t/s", count, rounded) or "–",
			tone = tone,
			title = title,
			series = state.series,
			card = card,
		}
	end,
})

tern.on("unload", function()
	stopped = true
	if timer then
		timer:cancel()
		timer = nil
	end
end)

-- A timer(0) instead of a direct call: the first I/O run is its own timer call.
timer = tern.timer(0, poll)
