local Button = require('elements/Button')

-- WsQ: scenes of the film (controls item "wsq-scenes"). A button that opens a dark panel (like
-- the timeline lens) above it with one pictogram per kind of tag (usable name) found in the film,
-- with the number of its scenes in a badge when there is more than one. A click on a pictogram
-- jumps to that kind's next scene (first click the first one, then the second, and so on, round).
-- Kinds of importance 1 are at the end. The button closes the panel again.

---@class WsqScenes : Button
local WsqScenes = class(Button)

function WsqScenes:new(id, props) return Class.new(self, id, props) --[[@as WsqScenes]] end
function WsqScenes:init(id, props)
	props.icon = props.icon or 'video_library'
	props.tooltip = props.tooltip or 'Sceny'
	props.on_click = function() self:toggle() end
	Button.init(self, id, props)
	self.open = false
end

function WsqScenes:toggle()
	self.open = not self.open
	self.active = self.open
	request_render()
end

-- Kinds of tags in the film, in the order of their first scene; importance 1 at the end.
function WsqScenes:kinds()
	local list, by = {}, {}
	if not wsq_tags then return list end
	for _, tag in ipairs(wsq_tags.list or {}) do
		if wsq_tags.visible(tag) then
			local kind = by[tag.code]
			if not kind then
				kind = {code = tag.code, tags = {}, first = tag, order = #list}
				by[tag.code] = kind
				list[#list + 1] = kind
			end
			kind.tags[#kind.tags + 1] = tag
		end
	end
	local has_priority = wsq_tags.has_priority()
	for _, kind in ipairs(list) do
		kind.border = has_priority and wsq_tags.priority(wsq_tags.group(kind.first)) == 1
		table.sort(kind.tags, function(a, b) return a.time < b.time end)
	end
	table.sort(list, function(a, b)
		if a.border ~= b.border then return b.border end
		return a.order < b.order
	end)
	return list
end

-- The kind's next scene after the current position (the first one again after the last);
-- its number is its order on the timeline.
function WsqScenes:next_of(kind)
	local now = (state.time or 0) + 0.5
	for i, tag in ipairs(kind.tags) do
		if tag.time > now then return tag, i end
	end
	return kind.tags[1], 1
end

-- The kind's scene the film is in now (the last one that has started), nil before the first one.
function WsqScenes:current_of(kind)
	local now = (state.time or 0) + 0.5
	local index
	for i, tag in ipairs(kind.tags) do
		if tag.time <= now then index = i else break end
	end
	return index
end

function WsqScenes:jump(kind)
	local tag, index = self:next_of(kind)
	mp.commandv('seek', tostring(tag.time), 'absolute+exact')
	mp.osd_message(wsq_tags.name(tag) .. '  ' .. index .. '/' .. #kind.tags, 1.5)
end

-- the panel's rectangle (to keep the controls visible while the cursor is on it)
function WsqScenes:get_visibility()
	local panel = self.panel_rect
	if self.open and panel and cursor.x >= panel.ax and cursor.x <= panel.bx
		and cursor.y >= panel.ay and cursor.y <= panel.by then
		return 1
	end
	return Button.get_visibility(self)
end

function WsqScenes:render()
	local kinds = self:kinds()
	self.is_clickable = #kinds > 0
	if #kinds == 0 and self.open then self.open, self.active = false, false end
	local ass = Button.render(self)
	self.panel_rect = nil
	local visibility = self:get_visibility()
	if not ass or not self.open or visibility <= 0 then return ass end

	local size = self.by - self.ay
	local spacing = round(2 * state.scale)
	local pad = round(3 * state.scale)
	local inner = size - round(size * 0.12) * 2
	-- the panel stands next to the button (on its left, in the controls row); when the kinds don't
	-- fit in one row, more rows go upwards
	local margin = round(options.controls_margin * state.scale)
	local gap = round(4 * state.scale)
	local max_w = self.ax - gap - margin
	local per_row = math.max(1, math.min(#kinds, math.floor((max_w - pad * 2 + spacing) / (size + spacing))))
	local rows = math.ceil(#kinds / per_row)
	local panel_w = per_row * size + (per_row - 1) * spacing + pad * 2
	local panel_h = rows * size + (rows - 1) * spacing + pad * 2
	local pbx = self.ax - gap
	local pax = pbx - panel_w
	local pby = self.by + pad
	local pay = pby - panel_h
	self.panel_rect = {ax = pax, ay = pay, bx = pax + panel_w, by = pby}
	ass:rect(pax, pay, pax + panel_w, pby, {color = bg, opacity = visibility * config.opacity.timeline, radius = state.radius})
	cursor:zone('primary_down', self.panel_rect, function() end)

	local spec, hovered = {}, nil
	for i, kind in ipairs(kinds) do
		local col, row = (i - 1) % per_row, math.floor((i - 1) / per_row)
		local ax = pax + pad + col * (size + spacing)
		local ay = pay + pad + row * (size + spacing)
		local box = {ax = ax, ay = ay, bx = ax + size, by = ay + size}
		if get_point_to_rectangle_proximity(cursor, box) == 0 then
			hovered = {kind = kind, box = box}
			ass:rect(box.ax, box.ay, box.bx, box.by, {color = fg, opacity = visibility * 0.15, radius = state.radius})
		end
		local iax, iay = ax + round(size * 0.12), ay + round(size * 0.12)
		local cut, badge = '', nil
		local n = #kind.tags
		if n > 1 then
			-- number of scenes on the top right corner (hole of its shape in the pictogram)
			local text = tostring(n)
			local bh = math.max(round(9 * state.scale), round(inner * 0.4))
			local fs = round(bh * 0.8)
			local bw = math.max(bh, round(text_width(text, {size = fs, bold = true}) + bh * 0.45))
			local b1x = iax + inner + round(bh * 0.3)
			local b0x, b0y = b1x - bw, iay - round(bh * 0.25)
			local m = math.max(1, round(state.scale))
			cut = string.format('cut%dx%dx%dx%dx%d:', b0x - iax - m, b0y - iay - m, b1x - iax + m, b0y + bh - iay + m,
				math.floor(bh / 2) + m)
			badge = {ax = b0x, ay = b0y, bx = b1x, by = b0y + bh, text = text, fs = fs}
		end
		local icon = wsq_tags.icon(kind.first)
		if icon then
			spec[#spec + 1] = string.format('%d,%d,%d,%d,%.3f,%s%s', iax, iay, inner, inner, visibility, cut, icon)
		else
			ass:txt((box.ax + box.bx) / 2, (box.ay + box.by) / 2, 5, kind.code:sub(1, 3), {
				size = round(inner * 0.35), color = fg, opacity = visibility,
			})
		end
		if badge then
			ass:rect(badge.ax, badge.ay, badge.bx, badge.by, {
				color = 'ffffff', opacity = visibility, radius = math.floor((badge.by - badge.ay) / 2),
			})
			ass:txt((badge.ax + badge.bx) / 2, (badge.ay + badge.by) / 2, 5, badge.text, {
				size = badge.fs, color = '000000', bold = true, opacity = visibility,
			})
		end
		cursor:zone('primary_down', box, function() self:jump(kind) end)
	end
	wsq_overlay_stage(options.scenes_overlay_id, table.concat(spec, '|'))

	if hovered then
		local kind = hovered.kind
		-- the scene the film is in now (a click goes to the next one)
		local index = self:current_of(kind)
		local text = wsq_tags.name(kind.first) .. '  ' .. (index or '–') .. '/' .. #kind.tags
		ass:tooltip(hovered.box, text, {size = round((self.by - self.ay) * 0.45), offset = round(2 * state.scale)})
	end
	return ass
end

return WsqScenes
