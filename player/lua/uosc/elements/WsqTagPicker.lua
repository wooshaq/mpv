--[[ WsQ: tag picker - a grid of the user's pictograms (no captions). Click = add a tag at the
current time. The name shows only while hovering. Small action buttons under the grid. ]]

local Element = require('elements/Element')

---@class WsqTagPicker : Element
local WsqTagPicker = class(Element)

function WsqTagPicker:new() return Class.new(self) --[[@as WsqTagPicker]] end
function WsqTagPicker:init()
	Element.init(self, 'wsq_tag_picker', {render_order = 1001, ignores_curtain = true})
	self.time = state.time or mp.get_property_native('time-pos') or 0
	self:add_key_binding('esc', function() self:close() end)
	self:add_key_binding('t', function() self:close() end)
	self:add_key_binding('mbtn_right', function() self:close() end)
	-- 1-9 pick the n-th pictogram
	for i = 1, 9 do
		self:add_key_binding(tostring(i), function()
			local entry = wsq_tags.names[i]
			if entry then self:pick(entry) end
		end)
	end
	Elements:maybe('curtain', 'register', self.id)
	request_render()
end

function WsqTagPicker:destroy()
	Elements:maybe('curtain', 'unregister', self.id)
	Element.destroy(self)
end

function WsqTagPicker:close()
	Elements:remove(self.id)
	cursor:queue_autohide()
end

function WsqTagPicker:pick(entry)
	self:close()
	wsq_tags.add(entry.code, entry.icon, self.time)
end

function WsqTagPicker:render()
	local ass = assdraw.ass_new()
	local entries = wsq_tags.names
	local scale = state.scale
	local style = wsq_tags.style or {}
	local cell = round((style.picker_size or 56) * scale)
	local gap = round(6 * scale)
	local padding = round(10 * scale)
	local font_size = round(14 * scale)

	-- Grid: at most 8 columns and 80% of the window; cells shrink when there are many pictograms
	local count = math.max(#entries, 1)
	local cols = math.min(count, 8)
	local rows = math.ceil(count / cols)
	local actions_h = round(32 * scale)
	local actions_count = 5
	local actions_w = actions_count * actions_h + (actions_count - 1) * gap + padding * 2
	local function size_for(c)
		-- at least as wide as the row of action buttons
		return math.max(cols * c + (cols - 1) * gap + padding * 2, actions_w),
			rows * c + (rows - 1) * gap + padding * 3 + actions_h
	end
	local w, h = size_for(cell)
	while (w > display.width * 0.9 or h > display.height * 0.85) and cell > 16 do
		cell = cell - 2
		w, h = size_for(cell)
	end
	local ax, ay = round((display.width - w) / 2), round((display.height - h) / 2)
	local grid_off = round((w - (cols * cell + (cols - 1) * gap + padding * 2)) / 2)
	local bx, by = ax + w, ay + h

	-- Click outside closes, clicks on the panel are absorbed
	cursor:zone('primary_down', display, function() self:close() end)
	cursor:zone('primary_down', {ax = ax, ay = ay, bx = bx, by = by}, function() end)

	ass:rect(ax, ay, bx, by, {
		color = bg, opacity = config.opacity.menu, radius = state.radius > 0 and state.radius + padding or 0,
	})

	local images, hovered = {}, nil
	if #entries == 0 then
		ass:txt(ax + w / 2, ay + padding + cell / 2, 5, 'Brak tagów w ' .. options.tags_config, {
			size = font_size, color = fg, opacity = 0.6,
		})
	end
	for i, entry in ipairs(entries) do
		local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
		local cax = ax + padding + grid_off + col * (cell + gap)
		local cay = ay + padding + row * (cell + gap)
		local rect = {ax = cax, ay = cay, bx = cax + cell, by = cay + cell}
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0
		if is_hovered then
			hovered = {entry = entry, rect = rect}
			ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {color = fg, opacity = 0.15, radius = state.radius})
		end
		local icon = wsq_tags.icon_path(entry.icon)
		local inset = round(cell * 0.08)
		if icon then
			images[#images + 1] = string.format('%d,%d,%d,%d,%.3f,%s',
				rect.ax + inset, rect.ay + inset, cell - inset * 2, cell - inset * 2, 1, icon)
		else
			-- no picture: short usable name in a box
			ass:rect(rect.ax + inset, rect.ay + inset, rect.bx - inset, rect.by - inset, {
				color = fg, opacity = 0.12, radius = state.radius,
			})
			ass:txt(rect.ax + cell / 2, rect.ay + cell / 2, 5, entry.code:sub(1, 4), {
				size = round(cell * 0.28), color = fg, opacity = 0.8,
			})
		end
		cursor:zone('primary_down', rect, function() self:pick(entry) end)
	end

	-- Actions under the grid
	local actions = {
		{icon = 'add', label = 'Nowa sekcja (tymczasowa ikona) i tag w tym miejscu', fn = function() wsq_tags.new_section() end},
		{icon = 'delete', label = 'Usuń najbliższy tag (±3 s)', fn = function() wsq_tags.remove_nearest() end},
		{icon = 'format_list_bulleted', label = 'Tagi w tym pliku', fn = function() wsq_tags.open_list_menu() end},
		{icon = 'file_download', label = 'Wyciągnij tagi z MKV do pliku obok filmu', fn = function() wsq_tags.extract_from_mkv() end},
		{icon = 'save', label = 'Zapisz tagi do MKV (bez remuxu)', fn = function() wsq_tags.save_to_mkv() end},
	}
	local a_size = actions_h
	local a_total = #actions * a_size + (#actions - 1) * gap
	local a_ax = ax + round((w - a_total) / 2)
	local a_ay = by - padding - a_size
	local hovered_action
	for i, action in ipairs(actions) do
		local rax = a_ax + (i - 1) * (a_size + gap)
		local rect = {ax = rax, ay = a_ay, bx = rax + a_size, by = a_ay + a_size}
		local is_hovered = get_point_to_rectangle_proximity(cursor, rect) == 0
		if is_hovered then
			hovered_action = {action = action, rect = rect}
			ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {color = fg, opacity = 0.15, radius = state.radius})
		end
		ass:icon(rect.ax + a_size / 2, rect.ay + a_size / 2, a_size * 0.6, action.icon, {
			color = fg, opacity = is_hovered and 1 or 0.6,
		})
		cursor:zone('primary_down', rect, function()
			self:close()
			action.fn()
		end)
	end

	-- Name only while hovering
	local tip = hovered and {text = hovered.entry.name, rect = hovered.rect}
		or hovered_action and {text = hovered_action.action.label, rect = hovered_action.rect}
	if tip then
		-- names above the pictograms, action labels below the panel so they don't cover the grid
		ass:tooltip(tip.rect, tip.text, {
			size = font_size, offset = gap, margin = gap, bold = hovered ~= nil, align = hovered and 8 or 2,
		})
	end

	wsq_overlay_stage(options.menu_overlay_id, table.concat(images, '|'))
	return ass
end

return WsqTagPicker
