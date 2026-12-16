local Element = require('elements/Element')

---@class Timeline : Element
local Timeline = class(Element)

function Timeline:new() return Class.new(self) --[[@as Timeline]] end
function Timeline:init()
	Element.init(self, 'timeline', {render_order = 5})
	---@type false|{pause: boolean, distance: number, last: {x: number, y: number}}
	self.pressed = false
	self.obstructed = false
	self.size = 0
	self.progress_size = 0
	self.min_progress_size = 0 -- used for `flash-progress`
	self.font_size = 0
	self.top_border = 0
	self.line_width = 0
	self.progress_line_width = 0
	self.is_hovered = false
	self.has_thumbnail = false
	self.wsq_lifted = {}

	self:decide_progress_size()
	self:update_dimensions()

	-- Release any dragging when file gets unloaded
	self:register_mp_event('end-file', function() self.pressed = false end)
end

function Timeline:get_visibility()
	-- WsQ: keep the timeline expanded while a fan of grouped tags is open above it
	if self.wsq_fan_key then return 1 end
	return math.max(Elements:maybe('controls', 'get_visibility') or 0, Element.get_visibility(self))
end

function Timeline:decide_enabled()
	local previous = self.enabled
	self.enabled = not self.obstructed and state.duration ~= nil and state.duration > 0 and state.time ~= nil
	if not self.enabled then wsq_tags.clear_overlay() end
	if self.enabled ~= previous then Elements:trigger('timeline_enabled', self.enabled) end
end

function Timeline:get_effective_size()
	if Elements:v('speed', 'dragging') then return self.size end
	local progress_size = math.max(self.min_progress_size, self.progress_size)
	return progress_size + math.ceil((self.size - self.progress_size) * self:get_visibility())
end

function Timeline:get_is_hovered() return self.enabled and self.is_hovered end

function Timeline:update_dimensions()
	self.size = round(options.timeline_size * state.scale)
	-- WsQ: expanded timeline grows with the window (wsq-tags-style.conf)
	local style = wsq_tags and wsq_tags.style
	if style and style.timeline_auto_pct > 0 and display.height and display.height > 0 then
		local auto = round(display.height * style.timeline_auto_pct / 100)
		local min = math.max(self.size, style.timeline_auto_min)
		self.size = clamp(min, auto, math.max(min, style.timeline_auto_max))
	end
	-- WsQ: a bit taller when the file has tags, so pictograms stay readable in small windows
	if style and #wsq_tags.list > 0 and style.timeline_tags_min > 0 then
		self.size = math.max(self.size, round(style.timeline_tags_min))
	end
	self.top_border = round(options.timeline_border * state.scale)
	self.line_width = round(options.timeline_line_width * state.scale)
	self.progress_line_width = round(options.progress_line_width * state.scale)
	self.font_size = math.floor(math.min((self.size + 60 * state.scale) * 0.2, self.size * 0.96) * options.font_scale)
	local window_border_size = Elements:v('window_border', 'size', 0)
	self.ax = window_border_size
	self.ay = display.height - window_border_size - self.size - self.top_border
	self.bx = display.width - window_border_size
	self.by = display.height - window_border_size
	self.width = self.bx - self.ax
	self.chapter_size = math.max((self.by - self.ay) / 10, 3)
	self.chapter_size_hover = self.chapter_size * 2

	-- Disable if not enough space
	local available_space = display.height - window_border_size * 2 - Elements:v('top_bar', 'size', 0)
	self.obstructed = available_space < self.size + 10
	self:decide_enabled()
end

function Timeline:decide_progress_size()
	local show = options.progress == 'always'
		or (options.progress == 'fullscreen' and state.fullormaxed)
		or (options.progress == 'windowed' and not state.fullormaxed)
	self.progress_size = show and options.progress_size or 0
end

function Timeline:toggle_progress()
	local current = self.progress_size
	self:tween_property('progress_size', current, current > 0 and 0 or options.progress_size)
	request_render()
end

function Timeline:flash_progress()
	if self.enabled and options.flash_duration > 0 then
		if not self._flash_progress_timer then
			self._flash_progress_timer = mp.add_timeout(options.flash_duration / 1000, function()
				self:tween_property('min_progress_size', options.progress_size, 0)
			end)
			self._flash_progress_timer:kill()
		end

		self:tween_stop()
		self.min_progress_size = options.progress_size
		request_render()
		self._flash_progress_timer.timeout = options.flash_duration / 1000
		self._flash_progress_timer:kill()
		self._flash_progress_timer:resume()
	end
end

function Timeline:get_time_at_x(x)
	local line_width = (options.timeline_style == 'line' and self.line_width - 1 or 0)
	local time_width = self.width - line_width - 1
	local fax = (time_width) * state.time / state.duration
	local fbx = fax + line_width
	-- time starts 0.5 pixels in
	x = x - self.ax - 0.5
	if x > fbx then
		x = x - line_width
	elseif x > fax then
		x = fax
	end
	local progress = clamp(0, x / time_width, 1)
	return state.duration * progress
end

---@param fast? boolean
function Timeline:set_from_cursor(fast)
	if state.time and state.duration then
		mp.commandv('seek', self:get_time_at_x(cursor.x), fast and 'absolute+keyframes' or 'absolute+exact')
	end
end

function Timeline:clear_thumbnail()
	if self.has_thumbnail then
		mp.commandv('script-message-to', 'thumbfast', 'clear')
		self.has_thumbnail = false
	end
end

function Timeline:handle_cursor_down()
	self.pressed = {pause = state.pause, distance = 0, last = {x = cursor.x, y = cursor.y}}
	mp.set_property_native('pause', true)
	self:set_from_cursor()
end
function Timeline:on_prop_duration() self:decide_enabled() end
function Timeline:on_prop_time() self:decide_enabled() end
function Timeline:on_prop_border() self:update_dimensions() end
function Timeline:on_prop_title_bar() self:update_dimensions() end
function Timeline:on_prop_fullormaxed()
	self:decide_progress_size()
	self:update_dimensions()
end
function Timeline:on_display() self:update_dimensions() end
function Timeline:on_options()
	self:decide_progress_size()
	self:update_dimensions()
end
function Timeline:handle_cursor_up()
	if self.pressed then
		mp.set_property_native('pause', self.pressed.pause)
		self.pressed = false
	end
end
function Timeline:on_global_mouse_leave()
	self.pressed = false
end

function Timeline:on_global_mouse_move()
	if self.pressed then
		self.pressed.distance = self.pressed.distance + get_point_to_point_proximity(self.pressed.last, cursor)
		self.pressed.last.x, self.pressed.last.y = cursor.x, cursor.y
		if state.is_video and math.abs(cursor:get_velocity().x) / self.width * state.duration > 30 then
			self:set_from_cursor(true)
		else
			self:set_from_cursor()
		end
	end
end

function Timeline:render()
	if self.size == 0 then
		self:clear_thumbnail()
		wsq_tags.clear_overlay()
		return
	end

	local size = self:get_effective_size()
	local visibility = self:get_visibility()
	self.is_hovered = false

	if size < 1 then
		self:clear_thumbnail()
		wsq_tags.clear_overlay()
		return
	end

	if self.proximity_raw == 0 then
		self.is_hovered = true
	end
	if visibility > 0 then
		cursor:zone('primary_down', self, function()
			self:handle_cursor_down()
			cursor:once('primary_up', function() self:handle_cursor_up() end)
		end)
		if config.timeline_step ~= 0 then
			cursor:zone('wheel_down', self, function()
				mp.commandv('seek', -config.timeline_step, config.timeline_step_flag)
			end)
			cursor:zone('wheel_up', self, function()
				mp.commandv('seek', config.timeline_step, config.timeline_step_flag)
			end)
		end
	end

	local ass = assdraw.ass_new()
	local progress_size = math.max(self.min_progress_size, self.progress_size)

	-- Text opacity rapidly drops to 0 just before it starts overflowing, or before it reaches progress_size
	local hide_text_below = math.max(self.font_size * 0.8, progress_size * 2)
	local hide_text_ramp = hide_text_below / 2
	local text_opacity = clamp(0, size - hide_text_below, hide_text_ramp) / hide_text_ramp

	local tooltip_gap = round(2 * state.scale)
	local timestamp_gap = tooltip_gap

	local spacing = math.max(math.floor((self.size - self.font_size) / 2.5), 4)
	local progress = state.time / state.duration
	local is_line = options.timeline_style == 'line'

	-- Foreground & Background bar coordinates
	local bax, bay, bbx, bby = self.ax, self.by - size - self.top_border, self.bx, self.by
	local fax, fay, fbx, fby = 0, bay + self.top_border, 0, bby
	local fcy = fay + (size / 2)

	local line_width = 0

	if is_line then
		local minimized_fraction = 1 - math.min((size - progress_size) / ((self.size - progress_size) / 8), 1)
		local progress_delta = progress_size > 0 and self.progress_line_width - self.line_width or 0
		line_width = self.line_width + (progress_delta * minimized_fraction)
		fax = bax + (self.width - line_width) * progress
		fbx = fax + line_width
		line_width = line_width - 1
	else
		fax, fbx = bax, bax + self.width * progress
	end

	local foreground_size = fby - fay
	local foreground_coordinates = round(fax) .. ',' .. fay .. ',' .. round(fbx) .. ',' .. fby -- for clipping

	-- time starts 0.5 pixels in
	local time_ax = bax + 0.5
	local time_width = self.width - line_width - 1

	-- time to x: calculates x coordinate so that it never lies inside of the line
	local function t2x(time)
		local x = time_ax + time_width * time / state.duration
		return time <= state.time and x or x + line_width
	end

	-- Background
	ass:new_event()
	ass:pos(0, 0)
	ass:append('{\\rDefault\\an7\\blur0\\bord0\\1c&H' .. bg .. '}')
	ass:opacity(config.opacity.timeline)
	ass:draw_start()
	ass:rect_cw(bax, bay, fax, bby) --left of progress
	ass:rect_cw(fbx, bay, bbx, bby) --right of progress
	ass:rect_cw(fax, bay, fbx, fay) --above progress
	ass:draw_stop()

	-- Progress
	ass:rect(fax, fay, fbx, fby, {opacity = config.opacity.position})

	-- Uncached ranges
	if state.uncached_ranges then
		local opts = {size = 80, anchor_y = fby}
		local texture_char = visibility > 0 and 'b' or 'a'
		local offset = opts.size / (visibility > 0 and 24 or 28)
		for _, range in ipairs(state.uncached_ranges) do
			if options.timeline_cache then
				local ax = range[1] < 0.5 and bax or math.floor(t2x(range[1]))
				local bx = range[2] > state.duration - 0.5 and bbx or math.ceil(t2x(range[2]))
				opts.color, opts.opacity, opts.anchor_x = 'ffffff', 0.4 - (0.2 * visibility), bax
				ass:texture(ax, fay, bx, fby, texture_char, opts)
				opts.color, opts.opacity, opts.anchor_x = '000000', 0.6 - (0.2 * visibility), bax + offset
				ass:texture(ax, fay, bx, fby, texture_char, opts)
			end
		end
	end

	-- Custom ranges
	for _, chapter_range in ipairs(state.chapter_ranges) do
		local rax = chapter_range.start < 0.1 and bax or t2x(chapter_range.start)
		local rbx = chapter_range['end'] > state.duration - 0.1 and bbx
			or t2x(math.min(chapter_range['end'], state.duration))
		ass:rect(rax, fay, rbx, fby, {color = chapter_range.color, opacity = chapter_range.opacity})
	end

	-- Chapters
	local hovered_chapter = nil
	if (config.opacity.chapters > 0 and (#state.chapters > 0 or state.ab_loop_a or state.ab_loop_b)) then
		local diamond_radius = math.min(math.max(1, foreground_size * 0.8), self.chapter_size)
		local diamond_radius_hovered = diamond_radius * 2
		local diamond_border = options.timeline_border and math.max(options.timeline_border, 1) or 1

		if diamond_radius > 0 then
			local function draw_chapter(time, radius)
				local chapter_x, chapter_y = t2x(time), fay - 1
				ass:new_event()
				ass:append(string.format(
					'{\\pos(0,0)\\rDefault\\an7\\blur0\\yshad0.01\\bord%f\\1c&H%s\\3c&H%s\\4c&H%s\\1a&H%02X&\\3a&H00&\\4a&H00&}',
					diamond_border, fg, bg, bg, opacity_to_alpha(config.opacity.chapters)
				))
				ass:draw_start()
				ass:move_to(chapter_x - radius, chapter_y)
				ass:line_to(chapter_x, chapter_y - radius)
				ass:line_to(chapter_x + radius, chapter_y)
				ass:line_to(chapter_x, chapter_y + radius)
				ass:draw_stop()
			end

			if #state.chapters > 0 then
				-- Find hovered chapter indicator
				local closest_delta = math.huge

				if self.proximity_raw < diamond_radius_hovered then
					for i, chapter in ipairs(state.chapters) do
						local chapter_x, chapter_y = t2x(chapter.time), fay - 1
						local cursor_chapter_delta = math.sqrt((cursor.x - chapter_x) ^ 2 + (cursor.y - chapter_y) ^ 2)
						if cursor_chapter_delta <= diamond_radius_hovered and cursor_chapter_delta < closest_delta then
							hovered_chapter, closest_delta = chapter, cursor_chapter_delta
							self.is_hovered = true
						end
					end
				end

				for i, chapter in ipairs(state.chapters) do
					if chapter ~= hovered_chapter then draw_chapter(chapter.time, diamond_radius) end
					local circle = {point = {x = t2x(chapter.time), y = fay - 1}, r = diamond_radius_hovered}
					if visibility > 0 then
						cursor:zone('primary_down', circle, function()
							mp.commandv('seek', chapter.time, 'absolute+exact')
						end)
					end
				end

				-- Render hovered chapter above others
				if hovered_chapter then
					draw_chapter(hovered_chapter.time, diamond_radius_hovered)
					timestamp_gap = tooltip_gap + round(diamond_radius_hovered)
				else
					timestamp_gap = tooltip_gap + round(diamond_radius)
				end
			end

			-- A-B loop indicators
			local has_a, has_b = state.ab_loop_a and state.ab_loop_a >= 0, state.ab_loop_b and state.ab_loop_b > 0
			local ab_radius = round(math.min(math.max(8, foreground_size * 0.25), foreground_size))

			---@param time number
			---@param kind 'a'|'b'
			local function draw_ab_indicator(time, kind)
				local x = t2x(time)
				ass:new_event()
				ass:append(string.format(
					'{\\pos(0,0)\\rDefault\\an7\\blur0\\yshad0.01\\bord%f\\1c&H%s\\3c&H%s\\4c&H%s\\1a&H%02X&\\3a&H00&\\4a&H00&}',
					diamond_border, fg, bg, bg, opacity_to_alpha(config.opacity.chapters)
				))
				ass:draw_start()
				ass:move_to(x, fby - ab_radius)
				if kind == 'b' then ass:line_to(x + 3, fby - ab_radius) end
				ass:line_to(x + (kind == 'a' and 0 or ab_radius), fby)
				ass:line_to(x - (kind == 'b' and 0 or ab_radius), fby)
				if kind == 'a' then ass:line_to(x - 3, fby - ab_radius) end
				ass:draw_stop()
			end

			if has_a then draw_ab_indicator(state.ab_loop_a, 'a') end
			if has_b then draw_ab_indicator(state.ab_loop_b, 'b') end
		end
	end

	-- WsQ: timeline tags. Expanded timeline: pictograms (PNG overlay via the
	-- wsq-icons command). Minimized progress bar: thin ticks above the bar.
	local tag_boxes, hovered_tag = {}, nil
	local wsq_fan = nil -- open group of tags: drawn last, above everything
	local hovered_tag_x = nil
	local hovered_tag_snap = false
	-- Tag x from its time only: t2x() shifts everything past the playhead by the line's width,
	-- which made pictograms jump by a pixel when the progress line passed them.
	local function tag_x(time) return round(time_ax + (time_width + line_width) * time / state.duration) end
	if #wsq_tags.list > 0 and state.duration and state.duration > 0 then
		if text_opacity > 0 then
			local icon_size = math.max(8, round(foreground_size * 0.8 * wsq_tags.style.icon_scale))
			local icon_y = round(fay + (foreground_size - icon_size) / 2)
			local tick_w = math.max(1, round(state.scale))
			local spec = {}

			-- Tags are grouped per group (4th field in wsq-tags.conf); see the stretch solver below.
			-- Layout from the fully expanded size, so it doesn't change while the timeline expands.
			local layout_size = math.max(8, round((self.size - self.top_border) * 0.8 * wsq_tags.style.icon_scale))
			local group_distance = layout_size * (wsq_tags.style.group_distance or 1)
			local mini_scale = wsq_tags.style.mini_icon_scale or 0.6
			local mini_size = math.max(6, round(icon_size * mini_scale))
			local has_priority = wsq_tags.has_priority()
			local digit_d = 2 * math.max(round(7 * state.scale), round(layout_size * 0.26))
			local mini_w = math.max(6, round(layout_size * mini_scale))
			local by_group, group_order = {}, {}
			for _, tag in ipairs(wsq_tags.list) do
				if tag.time >= 0 and tag.time <= state.duration and wsq_tags.visible(tag) then
					local group = wsq_tags.group(tag)
					if not by_group[group] then
						by_group[group] = {}
						group_order[#group_order + 1] = group
					end
					local items = by_group[group]
					items[#items + 1] = {tag = tag, cx = tag_x(tag.time)}
				end
			end
			local clusters = {}
			-- Each stretch of a group's tags (between two border pictograms) is split into single
			-- pictograms and runs (a number in a circle) so that marks don't cover each other, with as
			-- few runs as possible: cost = 10 per run (+ its length), 5 per pixel of overlap
			-- (icon_overlap x a pictogram's width of overlap is free, 35 % by default), up to 25 for
			-- cutting between two tags whose pictograms would overlap more than that, 8 for hanging
			-- the stretch's first / last tags on the neighbouring border pictogram's "+N" badge.
			local W = layout_size * (wsq_tags.style.group_distance or 1)
			local max_span = W * 2.5
			local tol = W * (wsq_tags.style.icon_overlap or 0.35)
			local tol_border = W * 0.1 -- a border pictogram is covered less
			local badge_w = round(layout_size * 0.15) -- the "+N" badge sticks out of the pictogram's corner this much
			local reach = W * 1.5
			local ATTACH = 8
			local function finish(run, group)
				run.group, run.rank = group, wsq_tags.priority(group)
				run.x = run.x_pref or (run[1].cx + run[#run].cx) / 2
				run.w = #run == 1 and layout_size or digit_d
				run.kind = #run == 1 and 'icon' or 'digit'
				return run
			end

			-- Border pictograms (importance 1, "! priorytet" first group or "= 1"): always full size at
			-- their exact place. Border tags closer than a pictogram form one border run: the first
			-- one's pictogram with a "+N" badge (the rest and the tags hung on it, shown in the lens).
			local bruns = {}
			if has_priority then
				local bitems = {}
				for _, group in ipairs(group_order) do
					if wsq_tags.priority(group) == 1 then
						for _, item in ipairs(by_group[group]) do
							item.group = group
							bitems[#bitems + 1] = item
						end
					end
				end
				table.sort(bitems, function(p, q) return p.cx < q.cx end)
				for _, item in ipairs(bitems) do
					local last = bruns[#bruns]
					if last and group_distance > 0 and item.cx - last.members[#last.members].cx < W - tol_border then
						last.members[#last.members + 1] = item
					else
						bruns[#bruns + 1] = {members = {item}, attached = {}}
					end
				end
			end
			local function badge_right(b)
				return b.members[1].cx + layout_size / 2 + (#b.members > 1 and badge_w or 0)
			end

			-- lb / rb: border runs left / right of the stretch (or nil)
			local function solve(items, lb, rb)
				local n = #items
				local left_edge = lb and badge_right(lb) or -math.huge
				local right_edge = rb and (rb.members[1].cx - layout_size / 2) or math.huge
				local best = {[0] = {cost = 0, right = left_edge, border = true}}
				local function offer(j, cand) if not best[j] or cand.cost < best[j].cost then best[j] = cand end end
				if lb then
					local bx = lb.members[1].cx
					for k = 1, n do
						if items[k].cx - bx > reach then break end
						offer(k, {cost = ATTACH + k * 0.1, right = bx + layout_size / 2 + badge_w, attach = true, border = true})
					end
				end
				for j = 1, n do
					for i = j, 1, -1 do
						local span = items[j].cx - items[i].cx
						if i < j and span > max_span then break end
						local p = best[i - 1]
						if p then
							local w = i == j and W or digit_d
							local x = (items[i].cx + items[j].cx) / 2
							if i < j then
								-- a run's number (not a time mark: its ticks are) may stand anywhere within its
								-- span, or half a pictogram beyond it, where it fits; when squeezed, in the middle
								local lo = math.max(items[i].cx - W / 2, p.right + w / 2)
								local hi = items[j].cx + W / 2
								if j == n then hi = math.min(hi, right_edge - w / 2) end
								x = lo <= hi and math.max(lo, math.min(hi, x)) or (lo + hi) / 2
							end
							local cost = p.cost + math.max(0, p.right - (x - w / 2) - (p.border and tol_border or tol)) * 5
							if i < j then cost = cost + 10 + span / W end
							-- cutting between two tags whose pictograms would really overlap costs up to 25
							if i > 1 then cost = cost + math.max(0, W - tol - (items[i].cx - items[i - 1].cx)) / W * 25 end
							offer(j, {cost = cost, right = x + w / 2, i = i, x = x})
						end
					end
				end
				-- end: the last mark against the right border, or the last tags hang on its badge
				local final, fj = math.huge, n
				for j = 0, n do
					local bj = best[j]
					if bj then
						local c = bj.cost + math.max(0, bj.right - right_edge - tol_border) * 5
						local ok = true
						if j < n then
							ok = rb ~= nil and rb.members[1].cx - items[j + 1].cx <= reach
							c = c + ATTACH + (n - j) * 0.1
						end
						if ok and c < final then final, fj = c, j end
					end
				end
				local runs = {}
				for k = fj + 1, n do rb.attached[#rb.attached + 1] = items[k] end
				local j = fj
				while j > 0 do
					local bj = best[j]
					if bj.attach then
						for k = 1, j do lb.attached[#lb.attached + 1] = items[k] end
						j = 0
					else
						local run = {}
						for k = bj.i, j do run[#run + 1] = items[k] end
						if bj.i < j then run.x_pref = bj.x end
						table.insert(runs, 1, run)
						j = bj.i - 1
					end
				end
				return runs
			end

			for _, group in ipairs(group_order) do
				local items = by_group[group]
				table.sort(items, function(p, q) return p.cx < q.cx end)
				if not (has_priority and wsq_tags.priority(group) == 1) then
					if group_distance <= 0 then
						for _, item in ipairs(items) do clusters[#clusters + 1] = finish({item}, group) end
					else
						local stretch, bi = {}, 1
						local function flush()
							if #stretch == 0 then return end
							for _, run in ipairs(solve(stretch, bruns[bi - 1], bruns[bi])) do
								clusters[#clusters + 1] = finish(run, group)
							end
							stretch = {}
						end
						for _, item in ipairs(items) do
							while bruns[bi] and bruns[bi].members[#bruns[bi].members].tag.time < item.tag.time do
								flush()
								bi = bi + 1
							end
							local b = bruns[bi]
							if b and item.tag.time >= b.members[1].tag.time then
								b.attached[#b.attached + 1] = item -- between the border run's own tags
							else
								stretch[#stretch + 1] = item
							end
						end
						flush()
					end
				end
			end
			-- a border pictogram whose "+N" badge would run into the next border pictogram takes that
			-- one (and everything between them) into its badge
			local joined = true
			while joined do
				joined = false
				for i = 1, #bruns - 1 do
					local A, B = bruns[i], bruns[i + 1]
					local badge = (#A.members + #A.attached) > 1 and badge_w or 0
					if B.members[1].cx - layout_size / 2 < A.members[1].cx + layout_size / 2 + badge - tol_border then
						for _, item in ipairs(B.members) do A.members[#A.members + 1] = item end
						for _, item in ipairs(B.attached) do A.attached[#A.attached + 1] = item end
						table.remove(bruns, i + 1)
						joined = true
						break
					end
				end
			end
			local kept = {}
			for _, c in ipairs(clusters) do
				local into
				for _, b in ipairs(bruns) do
					if c[1].tag.time >= b.members[1].tag.time and c[1].tag.time <= b.members[#b.members].tag.time then
						into = b
						break
					end
				end
				if into then
					for _, item in ipairs(c) do into.attached[#into.attached + 1] = item end
				else
					kept[#kept + 1] = c
				end
			end
			clusters = kept
			for _, b in ipairs(bruns) do
				local c = {}
				for _, item in ipairs(b.members) do c[#c + 1] = item end
				for _, item in ipairs(b.attached) do c[#c + 1] = item end
				table.sort(c, function(p, q) return p.cx < q.cx end)
				c.lead, c.kind, c.group, c.rank = b.members[1], 'border', b.members[1].group, 1
				c.x = b.members[1].cx
				c.w = layout_size
				c.place_w = layout_size + (#c > 1 and badge_w * 2 or 0)
				clusters[#clusters + 1] = c
			end

			-- Nothing is moved aside: single tags and border pictograms stand exactly at their time,
			-- runs show the number of their tags in a white circle, ticks on the top and bottom edges
			-- mark the real places of a run's (or a badge's) tags.
			local order = {}
			for i, c in ipairs(clusters) do order[i] = c end
			local function kind_order(c) return c.kind == 'border' and 0 or c.kind == 'icon' and 1 or 2 end
			table.sort(order, function(p, q)
				if kind_order(p) ~= kind_order(q) then return kind_order(p) < kind_order(q) end
				if p.rank ~= q.rank then return p.rank < q.rank end
				return p[1].cx < q[1].cx
			end)
			-- a single pictogram that would cover one of another group (not laid out together) shows "1"
			local placed = {}
			for _, c in ipairs(order) do
				if c.kind ~= 'digit' then
					for _, p in ipairs(placed) do
						local solved = p.group == c.group or p.kind == 'border' or c.kind == 'border'
						if not solved and math.abs(p.x - c.x) < (p.w + c.w) / 2 - 0.5 then
							c.kind = 'digit'
							break
						end
					end
					if c.kind ~= 'digit' then placed[#placed + 1] = c end
				end
			end
			-- numbers: where the solver put them, or right next to a pictogram they would cover
			local digit_r = math.max(round(7 * state.scale), round(icon_size * 0.26))
			local digit_y = round(fay + foreground_size / 2)
			for _, c in ipairs(order) do
				if c.kind == 'digit' then
					local x = c.x
					for _, p in ipairs(placed) do
						local pw = p.place_w or p.w
						local reach_p = pw / 2 + digit_r + round(2 * state.scale)
						if math.abs(p.x - x) < reach_p and not (p.kind == 'border' and p.group ~= c.group and x > p.x) then
							x = (x >= p.x and p.x + reach_p or p.x - reach_p)
							if x + digit_r > bbx then x = p.x - reach_p end
							if x - digit_r < bax then x = p.x + reach_p end
						end
					end
					c.dx = x
					placed[#placed + 1] = {x = x, w = digit_r * 2, group = c.group}
				end
			end

			local tick_h = round(3 * state.scale)
			local fan_open_key = self.wsq_fan_key
			self.wsq_fan_key = nil
			local function ticks(cluster, skip)
				for i = 1, #cluster do
					if cluster[i] ~= skip then
						local mx = round(cluster[i].cx) - 0.5
						ass:rect(mx, fay, mx + tick_w, fay + tick_h, {color = 'ffffff', opacity = text_opacity})
						ass:rect(mx, fby - tick_h, mx + tick_w, fby, {color = 'ffffff', opacity = text_opacity})
					end
				end
			end
			-- full pictogram of one tag at its exact place; lower half seeks to it exactly
			local function icon_box(tag, cx)
				local y = round(fay + (foreground_size - icon_size) / 2)
				return {ax = round(cx - icon_size / 2), ay = y, bx = round(cx - icon_size / 2) + icon_size, by = y + icon_size, tag = tag}
			end
			local function single(tag, cx, cut, no_hover)
				local box = icon_box(tag, cx)
				local icon = wsq_tags.icon(tag)
				if icon then
					spec[#spec + 1] = string.format('%d,%d,%d,%d,%.3f,%s%s', box.ax, box.ay, icon_size, icon_size, text_opacity, cut or '', icon)
					local lx = cx - 0.5
					if box.ay > fay then ass:rect(lx, fay, lx + tick_w, box.ay, {color = 'ffffff', opacity = text_opacity}) end
					if box.by < fby then ass:rect(lx, box.by, lx + tick_w, fby, {color = 'ffffff', opacity = text_opacity}) end
				else
					ass:rect(cx - 1, fay + 2, cx + 1, fby - 2, {color = fg, opacity = text_opacity * 0.8})
				end
				tag_boxes[#tag_boxes + 1] = box
				local lower = {ax = box.ax, ay = round((box.ay + box.by) / 2), bx = box.bx, by = fby}
				if visibility > 0 then
					cursor:zone('primary_down', lower, function() mp.commandv('seek', tag.time, 'absolute+exact') end)
				end
				local in_box = cursor.x >= box.ax and cursor.x <= box.bx and cursor.y >= box.ay and cursor.y <= box.by
				local in_lower = cursor.x >= lower.ax and cursor.x <= lower.bx and cursor.y >= lower.ay and cursor.y <= lower.by
				if (in_box or in_lower) and not no_hover then
					hovered_tag = tag
					hovered_tag_snap = cursor.y >= lower.ay
					hovered_tag_x = cx
					self.is_hovered = true
				end
			end
			-- lens just above the bar, opened by hovering the run's number or a "+N" badge:
			-- a magnified slice of the timeline with the tags' pictograms at their real places
			local function lens(cluster, box, anchor_x, title_tag)
				local first = cluster[1]
				local hovered_box = cursor.x >= box.ax and cursor.x <= box.bx and cursor.y >= box.ay and cursor.y <= box.by
				local key = string.format('%.3f|%s', first.tag.time, cluster.group)
				local fan_icon = math.max(icon_size, round(28 * state.scale))
				local pad = round(4 * state.scale)
				local n = #cluster
				-- distances from the exact times (positions on the bar are whole pixels)
				local px_per_sec = (time_width + line_width) / state.duration
				local span_px = (cluster[n].tag.time - first.tag.time) * px_per_sec
				local min_gap = math.huge
				for i = 2, n do min_gap = math.min(min_gap, (cluster[i].tag.time - cluster[i - 1].tag.time) * px_per_sec) end
				local m = 1
				if n > 1 then m = math.max(1, (fan_icon + pad) / math.max(min_gap, 0.02)) end
				local label_size = math.max(8, round(self.font_size * 0.65))
				local label_w = round(label_size * 0.55 * (state.duration >= 3600 and 7 or 5))
				local margin = math.max(round(fan_icon / 2 + pad * 2), label_w + pad * 2)
				local max_w = (bbx - bax) - pad * 2
				if span_px * m + margin * 2 > max_w then m = math.max(0.1, (max_w - margin * 2) / math.max(span_px, 0.01)) end
				local lens_w = round(span_px * m + margin * 2)
				local lens_h = fan_icon + pad * 3 + label_size
				local lens_ax = clamp(bax, round(anchor_x - lens_w / 2), bbx - lens_w)
				local lens_by = fay - self.top_border - round(4 * state.scale)
				local lens_ay = lens_by - lens_h
				local side = margin / m / px_per_sec
				local items = {}
				for i, item in ipairs(cluster) do
					items[i] = {tag = item.tag, cx = item.cx, lx = margin + (item.tag.time - first.tag.time) * px_per_sec * m}
				end
				local lift = round(self.font_size * 2.5)
				local in_fan = cursor.x >= lens_ax - 4 and cursor.x <= lens_ax + lens_w + 4
					and cursor.y >= lens_ay - lift and cursor.y <= lens_by + 4
				local in_path = cursor.x >= box.ax and cursor.x <= box.bx and cursor.y >= lens_ay - lift and cursor.y <= box.by
				if hovered_box or (fan_open_key == key and (in_fan or in_path)) then
					self.wsq_fan_key = key
					self.is_hovered = true
					wsq_fan = {
						cluster = items, icon = fan_icon, pad = pad, label_size = label_size,
						ax = lens_ax, ay = lens_ay, bx = lens_ax + lens_w, by = lens_by,
						t0 = math.max(0, first.tag.time - side), t1 = math.min(state.duration, cluster[n].tag.time + side),
						title_tag = title_tag,
					}
				end
			end

			for _, cluster in ipairs(clusters) do
				if cluster.kind == 'border' then
					local lead = cluster.lead
					ticks(cluster, lead)
					local lx = round(lead.cx)
					if #cluster > 1 then
						-- small "+N" badge on the pictogram's top right corner (the pictogram, an overlay drawn
						-- above the OSD, gets a hole of the badge's shape); hovering the pictogram shows its
						-- name and the lens with the tags hung on it
						local box = icon_box(lead.tag, lx)
						local text = '+' .. (#cluster - 1)
						local bh = math.max(round(9 * state.scale), round(icon_size * 0.36))
						local fs = round(bh * 0.8)
						local bw = math.max(bh, round(text_width(text, {size = fs, bold = true}) + bh * 0.45))
						local b1x = box.bx + round(bh * 0.35)
						local b0x, b0y = b1x - bw, box.ay - round(bh * 0.2)
						local m = math.max(1, round(state.scale))
						local cut = string.format('cut%dx%dx%dx%dx%d:', b0x - box.ax - m, b0y - box.ay - m,
							b1x - box.ax + m, b0y + bh - box.ay + m, math.floor(bh / 2) + m)
						single(lead.tag, lx, cut, true)
						ass:rect(b0x, b0y, b1x, b0y + bh, {color = 'ffffff', opacity = text_opacity, radius = math.floor(bh / 2)})
						ass:txt((b0x + b1x) / 2, b0y + bh / 2, 5, text, {
							size = fs, color = '000000', bold = true, opacity = text_opacity,
						})
						lens(cluster, {ax = box.ax, ay = math.min(box.ay, b0y), bx = math.max(box.bx, b1x), by = box.by, tag = lead.tag},
							lx, lead.tag)
					else
						single(lead.tag, lx)
					end
				elseif cluster.kind == 'digit' then
					ticks(cluster)
					local dx = round(cluster.dx)
					local box = {ax = dx - digit_r, ay = digit_y - digit_r, bx = dx + digit_r, by = digit_y + digit_r, tag = cluster[1].tag}
					ass:circle(dx, digit_y, digit_r, {color = 'ffffff', opacity = text_opacity})
					ass:txt(dx, digit_y, 5, tostring(#cluster), {
						size = round(digit_r * 1.35), color = '000000', bold = true, opacity = text_opacity,
					})
					tag_boxes[#tag_boxes + 1] = box
					lens(cluster, box, dx)
				else
					single(cluster[1].tag, round(cluster.x))
				end
			end
			wsq_tags.set_overlay(table.concat(spec, '|'))
		else
			wsq_tags.clear_overlay()
			local tick_w = math.max(1, round(state.scale))
			local tick_h = math.max(2, round(2 * state.scale))
			for _, tag in ipairs(wsq_tags.list) do
				if wsq_tags.visible(tag) then
					local x = round(tag_x(tag.time))
					ass:rect(x, fay - tick_h, x + tick_w, fay + 1, {color = 'ffffff', opacity = 1})
				end
			end
		end
	else
		wsq_tags.clear_overlay()
	end

	local function draw_timeline_timestamp(x, y, align, timestamp, opts)
		opts.color, opts.border_color = fgt, fg
		opts.clip = '\\clip(' .. foreground_coordinates .. ')'
		local func = options.time_precision > 0 and ass.timestamp or ass.txt
		func(ass, x, y, align, timestamp, opts)
		opts.color, opts.border_color = bgt, bg
		opts.clip = '\\iclip(' .. foreground_coordinates .. ')'
		func(ass, x, y, align, timestamp, opts)
	end

	-- Time values
	self.wsq_lifted = {}
	if text_opacity > 0 then
		local time_opts = {
			size = round(self.font_size * wsq_tags.style.time_scale), opacity = text_opacity, border = 2 * state.scale,
		}
		-- Upcoming cache time
		local cache_duration = state.cache_duration and state.cache_duration / state.speed or nil
		if cache_duration and options.buffered_time_threshold > 0
			and cache_duration < options.buffered_time_threshold then
			local margin = 5 * state.scale
			local x, align = fbx + margin, 4
			local cache_opts = {
				size = self.font_size * 0.8, opacity = text_opacity * 0.6, border = options.text_border * state.scale,
			}
			local human = round(cache_duration) .. 's'
			local width = text_width(human, cache_opts)
			local time_width = timestamp_width(state.time_human, time_opts)
			local time_width_end = timestamp_width(state.destination_time_human, time_opts)
			local min_x, max_x = bax + spacing + margin + time_width, bbx - spacing - margin - time_width_end
			if x < min_x then x = min_x elseif x + width > max_x then x, align = max_x, 6 end
			draw_timeline_timestamp(x, fcy, align, human, cache_opts)
		end

		-- WsQ: when a tag pictogram sits under a time value, that value moves above the bar.
		local function overlaps_tag(ax, bx)
			for _, box in ipairs(tag_boxes) do
				if box.bx >= ax and box.ax <= bx then return true end
			end
			return false
		end
		-- Lifted value is drawn in a pill like the hovered-time tooltip.
		local function draw_lifted(ax, bx, timestamp)
			local opts = {
				size = time_opts.size, offset = tooltip_gap, margin = tooltip_gap, responsive = false,
				timestamp = options.time_precision > 0, width_overwrite = bx - ax,
			}
			-- an open lens stands right above the bar: a value under it goes above the lens
			local above = bay
			if wsq_fan and bx >= wsq_fan.ax and ax <= wsq_fan.bx then above = wsq_fan.ay end
			local box = ass:tooltip({ax = ax, ay = above, bx = bx, by = bby}, timestamp, opts)
			local padding_x = round(time_opts.size / 3)
			local cx = clamp(tooltip_gap + (bx - ax) / 2 + padding_x, (ax + bx) / 2,
				display.width - tooltip_gap - (bx - ax) / 2 - padding_x)
			self.wsq_lifted[#self.wsq_lifted + 1] = {
				ax = cx - (bx - ax) / 2 - padding_x, bx = cx + (bx - ax) / 2 + padding_x, ay = box.ay,
			}
		end

		-- Elapsed time
		if state.time_human then
			local x = bax + spacing
			local width = timestamp_width(state.time_human, time_opts)
			if overlaps_tag(x, x + width) then
				draw_lifted(x, x + width, state.time_human)
			else
				draw_timeline_timestamp(x, fcy, 4, state.time_human, time_opts)
			end
		end

		-- End time
		if state.destination_time_human then
			local x = bbx - spacing
			local width = timestamp_width(state.destination_time_human, time_opts)
			if overlaps_tag(x - width, x) then
				draw_lifted(x - width, x, state.destination_time_human)
			else
				draw_timeline_timestamp(x, fcy, 6, state.destination_time_human, time_opts)
			end
		end
	end

	-- WsQ: the controls row above the timeline moves up above time values lifted over the bar
	do
		local lift = 0
		local margin = round(options.controls_margin * state.scale)
		for _, lifted in ipairs(self.wsq_lifted) do
			lift = math.max(lift, (self.ay - margin) - (lifted.ay - tooltip_gap))
		end
		lift = math.max(0, round(lift))
		if lift ~= (self.wsq_controls_lift or 0) then
			self.wsq_controls_lift = lift
			Elements:maybe('controls', 'update_dimensions')
		end
	end

	-- Hovered time and chapter
	local rendered_thumbnail = false
	if not wsq_fan and (self.proximity_raw == 0 or self.pressed or hovered_chapter or hovered_tag)
		and not Elements:v('speed', 'dragging') then
		-- (upper half of a tag pictogram: time follows the cursor; lower half: the tag's time)
		local snap = hovered_tag and hovered_tag_snap
		local cursor_x = hovered_chapter and t2x(hovered_chapter.time) or snap and hovered_tag_x or cursor.x
		local hovered_seconds = hovered_chapter and hovered_chapter.time or snap and hovered_tag.time
			or self:get_time_at_x(cursor.x)

		-- Cursor line
		-- 0.5 to switch when the pixel is half filled in
		local color = ((fax - 0.5) < cursor_x and cursor_x < (fbx + 0.5)) and bg or fg
		local ax, ay, bx, by = cursor_x - 0.5, fay, cursor_x + 0.5, fby
		ass:rect(ax, ay, bx, by, {color = color, opacity = 0.33})
		local tooltip_anchor = {ax = ax, ay = ay - self.top_border, bx = bx, by = by}

		-- Timestamp
		local opts = {
			size = round(self.font_size * wsq_tags.style.hover_time_scale), offset = timestamp_gap, margin = tooltip_gap,
			timestamp = options.time_precision > 0,
		}
		local hovered_time_human = format_time(hovered_seconds, state.duration)
		opts.width_overwrite = timestamp_width(hovered_time_human, opts)
		-- WsQ: if a lifted time value is under the pill, the pill goes higher still.
		if #self.wsq_lifted > 0 then
			local half = opts.width_overwrite / 2 + opts.size * 0.5
			local pax = clamp(bax, cursor_x - half, bbx - half * 2)
			local pbx = pax + half * 2
			for _, lifted in ipairs(self.wsq_lifted) do
				if lifted.bx >= pax and lifted.ax <= pbx then
					-- order from the bottom: bar > lifted time > hovered time > tag name
					opts.offset = math.max(opts.offset, tooltip_anchor.ay - lifted.ay + tooltip_gap)
				end
			end
		end
		tooltip_anchor = ass:tooltip(tooltip_anchor, hovered_time_human, opts)

		-- WsQ: full name of the hovered tag
		if hovered_tag then
			tooltip_anchor = ass:tooltip(tooltip_anchor, wsq_tags.name(hovered_tag), {
				size = round(self.font_size * wsq_tags.style.name_scale), offset = tooltip_gap, margin = tooltip_gap,
				bold = true, responsive = false,
			})
		end

		-- Thumbnail
		if not thumbnail.disabled
			and (not self.pressed or self.pressed.distance < 5)
			and thumbnail.width ~= 0
			and thumbnail.height ~= 0
		then
			local border = math.ceil(math.max(2, state.radius / 2) * state.scale)
			local thumb_x_margin, thumb_y_margin = border + tooltip_gap + bax, border + tooltip_gap
			local thumb_width, thumb_height = thumbnail.width, thumbnail.height
			local thumb_x = round(clamp(
				thumb_x_margin,
				cursor_x - thumb_width / 2,
				display.width - thumb_width - thumb_x_margin
			))
			local thumb_y = round(tooltip_anchor.ay - thumb_y_margin - thumb_height)
			local ax, ay = (thumb_x - border), (thumb_y - border)
			local bx, by = (thumb_x + thumb_width + border), (thumb_y + thumb_height + border)
			ass:rect(ax, ay, bx, by, {
				color = bg,
				border = 1,
				opacity = {main = config.opacity.thumbnail, border = 0.08 * config.opacity.thumbnail},
				border_color = fg,
				radius = state.radius,
			})
			local thumb_seconds = (state.rebase_start_time == false and state.start_time) and
				(hovered_seconds - state.start_time) or hovered_seconds
			mp.commandv('script-message-to', 'thumbfast', 'thumb', thumb_seconds, thumb_x, thumb_y)
			self.has_thumbnail, rendered_thumbnail = true, true
			tooltip_anchor.ay = ay
		end

		-- Chapter title
		if config.opacity.chapters > 0 and #state.chapters > 0 then
			local _, chapter = itable_find(state.chapters, function(c) return hovered_seconds >= c.time end,
				#state.chapters, 1)
			if chapter and not chapter.is_end_only then
				ass:tooltip(tooltip_anchor, chapter.title_wrapped, {
					size = self.font_size,
					offset = tooltip_gap,
					responsive = false,
					bold = true,
					width_overwrite = chapter.title_wrapped_width * self.font_size,
					lines = chapter.title_lines,
					margin = tooltip_gap,
				})
			end
		end
	end

	-- Clear thumbnail
	if not rendered_thumbnail then self:clear_thumbnail() end

	-- WsQ: lens of a run of tags: magnified slice of the timeline, pictograms at their real places
	if wsq_fan then
		local f = wsq_fan
		-- the lens stands right above the bar; time values lifted under it went above it (bar > lens > time)
		local spec = {}
		cursor:zone('primary_down', {ax = f.ax, ay = f.ay, bx = f.bx, by = f.by}, function() end)
		-- faint lines from the lens' bottom corners to the slice it shows on the bar
		local function slant(x1, y1, x2, y2)
			local w = math.max(1, state.scale) / 2
			ass:new_event()
			ass:append(string.format('{\\an7\\pos(0,0)\\bord0\\shad0\\1c&HFFFFFF&\\1a&H%02X&\\p1}', round(255 - 255 * 0.3)))
			ass:append(string.format('m %.1f %.1f l %.1f %.1f l %.1f %.1f l %.1f %.1f{\\p0}',
				x1 - w, y1, x1 + w, y1, x2 + w, y2, x2 - w, y2))
		end
		local x0, x1 = tag_x(f.t0), tag_x(f.t1)
		slant(f.ax + state.radius, f.by, x0, fay)
		slant(f.bx - state.radius, f.by, x1, fay)
		ass:rect(f.ax, f.ay, f.bx, f.by, {color = bg, opacity = config.opacity.timeline, radius = state.radius})
		local ls = f.label_size
		ass:txt(f.ax + f.pad * 2, f.by - f.pad, 1, format_time(f.t0, state.duration), {size = ls, color = fg, opacity = 0.6})
		ass:txt(f.bx - f.pad * 2, f.by - f.pad, 3, format_time(f.t1, state.duration), {size = ls, color = fg, opacity = 0.6})
		local hovered_item, hovered_rect
		local tick_w = math.max(1, round(state.scale))
		for _, item in ipairs(f.cluster) do
			local ix = round(f.ax + item.lx)
			local iax = ix - math.floor(f.icon / 2)
			local rect = {ax = iax, ay = f.ay + f.pad, bx = iax + f.icon, by = f.ay + f.pad + f.icon}
			local is_hovered = cursor.x >= rect.ax and cursor.x <= rect.bx and cursor.y >= rect.ay and cursor.y <= f.by
			-- tick under the pictogram down to the lens' bottom edge
			ass:rect(ix - 0.5, rect.by + round(f.pad / 2), ix - 0.5 + tick_w, f.by, {color = 'ffffff', opacity = is_hovered and 1 or 0.7})
			if is_hovered then
				hovered_item, hovered_rect = item, rect
				ass:rect(rect.ax - 2, rect.ay - 2, rect.bx + 2, rect.by + 2, {color = fg, opacity = 0.2, radius = state.radius})
				-- and its real place on the bar
				local rx = round(item.cx) - 0.5
				ass:rect(rx, fay, rx + tick_w, fby, {color = 'ffffff', opacity = 1})
			end
			local icon = wsq_tags.icon(item.tag)
			if icon then
				spec[#spec + 1] = string.format('%d,%d,%d,%d,%.3f,%s', rect.ax, rect.ay, f.icon, f.icon, 1, icon)
			else
				ass:txt((rect.ax + rect.bx) / 2, (rect.ay + rect.by) / 2, 5, item.tag.code:sub(1, 4), {
					size = round(f.icon * 0.3), color = fg,
				})
			end
			cursor:zone('primary_down', {ax = rect.ax, ay = rect.ay, bx = rect.bx, by = f.by},
				function() mp.commandv('seek', item.tag.time, 'absolute+exact') end)
		end
		hovered_rect = hovered_rect and {ax = hovered_rect.ax, ay = f.ay, bx = hovered_rect.bx, by = hovered_rect.by}
		local title_tag = hovered_item and hovered_item.tag or f.title_tag
		if title_tag then
			ass:tooltip(hovered_rect or {ax = f.ax, ay = f.ay, bx = f.bx, by = f.by},
				wsq_tags.name(title_tag) .. '  ' .. format_time(title_tag.time, state.duration), {
				size = round(self.font_size * wsq_tags.style.name_scale), offset = round(4 * state.scale), margin = tooltip_gap,
				bold = true, responsive = false,
			})
		end
		-- the fan's pictograms are added to the same overlay as the bar's
		wsq_frame = wsq_frame or {}
		local base = wsq_frame[options.tags_overlay_id]
		local extra = table.concat(spec, '|')
		if extra ~= '' then
			wsq_tags.set_overlay((base and base ~= '' and (base .. '|') or '') .. extra)
		end
	end

	return ass
end

return Timeline
