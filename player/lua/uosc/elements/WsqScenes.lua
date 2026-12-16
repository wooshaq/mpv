local Element = require('elements/Element')

-- WsQ: bar of the film's scenes (controls item "wsq-scenes"): one pictogram per kind of tag
-- (usable name) found in the film, with the number of its scenes in a badge when there is more
-- than one. A click jumps to that kind's next scene (first click the first one, then the second,
-- and so on, round). Kinds of importance 1 are at the end.

---@class WsqScenes : Element
local WsqScenes = class(Element)

function WsqScenes:new(props) return Class.new(self, props) --[[@as WsqScenes]] end
function WsqScenes:init(props)
	Element.init(self, 'wsq_scenes', props)
	self.next_index = {}
	self.count = -1
	self:register_mp_event('file-loaded', function() self.next_index = {} end)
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

-- Width wanted in the controls row: one square per kind.
function WsqScenes:sync_width(count)
	if count == self.count then return end
	self.count = count
	if self.control then
		-- squares plus the spacing between them
		self.control.ratio = count > 0 and (count + (count - 1) * options.controls_spacing / options.controls_size) or 0
		self.control.ratio_min = math.min(1, count)
		Elements:maybe('controls', 'update_dimensions')
	end
end

function WsqScenes:jump(kind)
	local index = self.next_index[kind.code] or 1
	if index > #kind.tags then index = 1 end
	local tag = kind.tags[index]
	self.next_index[kind.code] = index + 1
	mp.commandv('seek', tostring(tag.time), 'absolute+exact')
	mp.osd_message(wsq_tags.name(tag) .. '  ' .. index .. '/' .. #kind.tags, 1.5)
end

function WsqScenes:render()
	local kinds = self:kinds()
	self:sync_width(#kinds)
	local visibility = self:get_visibility()
	if visibility <= 0 or #kinds == 0 or not self.ax or self.bx - self.ax < 4 then return end

	local ass = assdraw.ass_new()
	local size = self.by - self.ay
	local spacing = round(options.controls_spacing * state.scale)
	local pad = round(size * 0.1)
	local icon_size = size - pad * 2
	local spec, hovered = {}, nil
	local x = self.ax
	for _, kind in ipairs(kinds) do
		if x + size > self.bx + 1 then break end
		local box = {ax = round(x), ay = self.ay, bx = round(x) + size, by = self.by}
		local is_hovered = get_point_to_rectangle_proximity(cursor, box) == 0
		if is_hovered then
			hovered = {kind = kind, box = box}
			ass:rect(box.ax, box.ay, box.bx, box.by, {
				color = fg, opacity = visibility * 0.15, radius = state.radius,
			})
		end
		local iax, iay = box.ax + pad, box.ay + pad
		local cut = ''
		local n = #kind.tags
		local badge
		if n > 1 then
			-- number of scenes on the top right corner (hole of its shape in the pictogram)
			local text = tostring(n)
			local bh = math.max(round(9 * state.scale), round(icon_size * 0.42))
			local fs = round(bh * 0.8)
			local bw = math.max(bh, round(text_width(text, {size = fs, bold = true}) + bh * 0.45))
			local b1x = iax + icon_size + round(bh * 0.3)
			local b0x, b0y = b1x - bw, iay - round(bh * 0.25)
			local m = math.max(1, round(state.scale))
			cut = string.format('cut%dx%dx%dx%dx%d:', b0x - iax - m, b0y - iay - m, b1x - iax + m, b0y + bh - iay + m,
				math.floor(bh / 2) + m)
			badge = {ax = b0x, ay = b0y, bx = b1x, by = b0y + bh, text = text, fs = fs}
		end
		local icon = wsq_tags.icon(kind.first)
		if icon then
			spec[#spec + 1] = string.format('%d,%d,%d,%d,%.3f,%s%s', iax, iay, icon_size, icon_size, visibility, cut, icon)
		else
			ass:txt((box.ax + box.bx) / 2, (box.ay + box.by) / 2, 5, kind.code:sub(1, 3), {
				size = round(icon_size * 0.35), color = fg, opacity = visibility,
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
		x = x + size + spacing
	end
	wsq_overlay_stage(options.scenes_overlay_id, table.concat(spec, '|'))

	if hovered then
		local kind = hovered.kind
		local index = self.next_index[kind.code] or 1
		if index > #kind.tags then index = 1 end
		local text = wsq_tags.name(kind.first) .. (#kind.tags > 1 and ('  ' .. index .. '/' .. #kind.tags) or '')
		ass:tooltip(hovered.box, text, {size = round((self.by - self.ay) * 0.45), offset = round(2 * state.scale)})
	end
	return ass
end

return WsqScenes
