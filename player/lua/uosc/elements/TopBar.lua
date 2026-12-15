local Element = require('elements/Element')

---@alias TopBarButtonProps {icon: string; hover_fg?: string; hover_bg?: string; command: (fun():string)}

---@class TopBar : Element
local TopBar = class(Element)

function TopBar:new() return Class.new(self) --[[@as TopBar]] end
function TopBar:init()
	self.wsq_cover_n = 0
	mp.observe_property('track-list', 'native', function(_, tracks) self:wsq_update_cover(tracks) end)
	Element.init(self, 'top_bar', {render_order = 4})
	self.size = 0
	self.icon_size, self.font_size, self.title_by = 1, 1, 1
	self.show_alt_title = false
	self.main_title, self.alt_title = nil, nil

	local function maximized_command()
		if state.platform == 'windows' then
			mp.command(state.border
				and (state.fullscreen and 'set fullscreen no;cycle window-maximized' or 'cycle window-maximized')
				or 'set window-maximized no;cycle fullscreen')
		else
			mp.command(state.fullormaxed and 'set fullscreen no;set window-maximized no' or 'set window-maximized yes')
		end
	end

	local close = {icon = 'close', hover_bg = '2311e8', hover_fg = 'ffffff', command = function() mp.command('quit') end}
	local max = {icon = 'crop_square', command = maximized_command}
	local min = {icon = 'minimize', command = function() mp.command('cycle window-minimized') end}
	self.buttons = options.top_bar_controls == 'left' and {close, max, min} or {min, max, close}

	self:decide_titles()
	self:decide_enabled()
	self:update_dimensions()
end

-- WsQ: cover attached to the file (MKV attachment cover.jpg / cover_land.jpg / small_cover.jpg...)
function TopBar:wsq_update_cover(tracks)
	self.wsq_cover = nil
	if options.cover_mkv then
		local best, best_score, has_video
		for _, t in ipairs(tracks or {}) do
			if t.type == 'video' then
				if t.image or t.albumart then
					local title = (t.title or ''):lower()
					local score = title:match('^cover[%._]') and not title:match('^cover_land') and 4
						or title:match('^cover') and 3
						or title:find('small') and 1 or 2
					if not best or score > best_score then best, best_score = t, score end
				else
					has_video = true
				end
			end
		end
		if best and has_video then
			self.wsq_cover_n = self.wsq_cover_n + 1
			local path = 'track:' .. best.id .. ':' .. self.wsq_cover_n
			local size = mp.command_native({'wsq-image-size', path})
			if type(size) == 'table' and (size.w or 0) > 0 and (size.h or 0) > 0 then
				self.wsq_cover = {path = path, w = size.w, h = size.h}
			end
		end
	end
	request_render()
end

-- WsQ: keep the top bar fully visible while the cursor is over the cover or the cast column
-- (they reach below the bar, where its proximity would fade it out)
function TopBar:update_proximity()
	Element.update_proximity(self)
	local box = self.wsq_hold
	if box and (self.wsq_last_visibility or 0) > 0.05 and not cursor.hidden
		and cursor.x >= box.ax and cursor.x <= box.bx and cursor.y >= box.ay and cursor.y <= box.by then
		self.proximity_raw, self.proximity = 0, 1
	end
end

function TopBar:decide_enabled()
	if options.top_bar == 'no-border' then
		self.enabled = not state.border or state.title_bar == false or state.fullscreen
	else
		self.enabled = options.top_bar == 'always'
	end
	self.enabled = self.enabled and (options.top_bar_controls or options.top_bar_title ~= 'no' or state.has_playlist)
end

function TopBar:decide_titles()
	self.alt_title = state.alt_title ~= '' and state.alt_title or nil
	self.main_title = state.title ~= '' and state.title or nil

	if (self.main_title == 'No file') then
		self.main_title = t('No file')
	end

	-- Fall back to alt title if main is empty
	if not self.main_title then
		self.main_title, self.alt_title = self.alt_title, nil
	end

	-- Deduplicate the main and alt titles by checking if one completely
	-- contains the other, and using only the longer one.
	if self.main_title and self.alt_title and not self.show_alt_title then
		local longer_title, shorter_title
		if #self.main_title < #self.alt_title then
			longer_title, shorter_title = self.alt_title, self.main_title
		else
			longer_title, shorter_title = self.main_title, self.alt_title
		end

		local escaped_shorter_title = regexp_escape(shorter_title --[[@as string]])
		if string.match(longer_title --[[@as string]], escaped_shorter_title) then
			self.main_title, self.alt_title = longer_title, nil
		end
	end
end

function TopBar:update_dimensions()
	self.size = round(options.top_bar_size * state.scale)
	self.icon_size = round(self.size * 0.5)
	self.font_size = math.floor((self.size - (math.ceil(self.size * 0.25) * 2)) * options.font_scale)
	local window_border_size = Elements:v('window_border', 'size', 0)
	self.ax = window_border_size
	self.ay = window_border_size
	self.bx = display.width - window_border_size
	self.by = self.size + window_border_size
end

function TopBar:toggle_title()
	if options.top_bar_alt_title_place ~= 'toggle' then return end
	self.show_alt_title = not self.show_alt_title
	request_render()
end

function TopBar:on_prop_title() self:decide_titles() end
function TopBar:on_prop_alt_title() self:decide_titles() end

function TopBar:on_prop_border()
	self:decide_enabled()
	self:update_dimensions()
end

function TopBar:on_prop_title_bar()
	self:decide_enabled()
	self:update_dimensions()
end

function TopBar:on_prop_fullscreen()
	self:decide_enabled()
	self:update_dimensions()
end

function TopBar:on_prop_maximized()
	self:decide_enabled()
	self:update_dimensions()
end

function TopBar:on_prop_has_playlist()
	self:decide_enabled()
	self:update_dimensions()
end

function TopBar:on_display() self:update_dimensions() end

function TopBar:on_options()
	self:decide_enabled()
	self:update_dimensions()
end

function TopBar:render()
	local visibility = self:get_visibility()
	self.wsq_last_visibility = visibility
	self.wsq_hold = nil
	if visibility <= 0 then return end
	local ass = assdraw.ass_new()
	local ax, bx = self.ax, self.bx
	local margin = math.floor((self.size - self.font_size) / 4)

	-- Window controls
	if options.top_bar_controls then
		local is_left, button_ax = options.top_bar_controls == 'left', 0
		if is_left then
			button_ax = ax
			ax = self.size * #self.buttons
		else
			button_ax = bx - self.size * #self.buttons
			bx = button_ax
		end

		for _, button in ipairs(self.buttons) do
			local rect = {ax = button_ax, ay = self.ay, bx = button_ax + self.size, by = self.by}
			local is_hover = get_point_to_rectangle_proximity(cursor, rect) == 0
			local opacity = is_hover and 1 or config.opacity.controls
			local button_fg = is_hover and (button.hover_fg or bg) or fg
			local button_bg = is_hover and (button.hover_bg or fg) or bg

			cursor:zone('primary_down', rect, button.command)

			local bg_size = self.size - margin
			local bg_ax, bg_ay = rect.ax + (is_left and margin or 0), rect.ay + margin
			local bg_bx, bg_by = bg_ax + bg_size, bg_ay + bg_size

			ass:rect(bg_ax, bg_ay, bg_bx, bg_by, {
				color = button_bg, opacity = visibility * opacity, radius = state.radius,
			})

			ass:icon(bg_ax + bg_size / 2, bg_ay + bg_size / 2, bg_size * 0.5, button.icon, {
				color = button_fg,
				border_color = button_bg,
				opacity = visibility,
				border = options.text_border * state.scale,
			})

			button_ax = button_ax + self.size
		end
	end

	-- Window title
	if state.title or state.has_playlist then
		local padding = self.font_size / 2
		local spacing = 1
		local left_aligned = options.top_bar_controls == 'left'
		local title_ax, title_bx, title_ay = ax + margin, bx - margin, self.ay + margin
		local wsq_left, wsq_spec, wsq_cover_by = title_ax, {}, nil

		-- WsQ: cover picture in the top left corner, before the title (as tall as title + chapter)
		local cover = self.wsq_cover
		if cover and not left_aligned then
			local ch = round((self.font_size * 1.3 + spacing + self.font_size * 0.8 * 1.3) * math.max(0.3, options.cover_scale or 1))
			local cw = math.min(round(ch * cover.w / cover.h), round((title_bx - title_ax) * 0.35))
			wsq_spec[#wsq_spec + 1] = string.format('%d,%d,%d,%d,%.3f,q%d:%s',
				round(title_ax), round(title_ay), cw, ch, visibility, state.radius, cover.path)
			self.wsq_hold = {ax = round(title_ax), ay = round(title_ay), bx = round(title_ax) + cw, by = round(title_ay) + ch}
			title_ax = title_ax + cw + margin
			wsq_cover_by = title_ay + ch
		end

		-- Playlist position
		if state.has_playlist then
			local text = state.playlist_pos .. '' .. state.playlist_count
			local formatted_text = '{\\b1}' .. state.playlist_pos .. '{\\b0\\fs' .. self.font_size * 0.9 .. '}/'
				.. state.playlist_count
			local opts = {size = self.font_size, wrap = 2, color = fgt, opacity = visibility}
			local rect_width = round(text_width(text, opts) + padding * 2)
			local ax = left_aligned and title_bx - rect_width or title_ax
			local rect = {
				ax = ax,
				ay = title_ay,
				bx = ax + rect_width,
				by = self.by - margin,
			}
			local opacity = get_point_to_rectangle_proximity(cursor, rect) == 0
				and 1 or config.opacity.playlist_position
			if opacity > 0 then
				ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
					color = fg, opacity = visibility * opacity, radius = state.radius,
				})
			end
			ass:txt(rect.ax + (rect.bx - rect.ax) / 2, rect.ay + (rect.by - rect.ay) / 2, 5, formatted_text, opts)
			if left_aligned then title_bx = rect.ax - margin else title_ax = rect.bx + margin end

			-- Click action
			cursor:zone('primary_down', rect, function() mp.command('script-binding uosc/playlist') end)
		end

		-- Skip rendering titles if there's not enough horizontal space
		if title_bx - title_ax > self.font_size * 3 and options.top_bar_title ~= 'no' then
			-- Main title
			local main_title = self.show_alt_title and self.alt_title or self.main_title
			if main_title then
				local opts = {
					size = self.font_size,
					wrap = 2,
					color = bgt,
					opacity = visibility,
					border = options.text_border * state.scale,
					border_color = bg,
				}
				local available_width = title_bx - title_ax
				local rect_ideal_width = round(text_width(main_title, opts) + padding * 2)
				local title_lines = {main_title}

				-- If the title doesn't fit on one line, wrap it onto multiple lines
				-- instead of clipping/shrinking it into a single line.
				if rect_ideal_width > available_width then
					-- wrap_text() wraps on word boundaries, so a single long word can
					-- still overshoot the target width. Ask for a slightly narrower
					-- target than what we have, then re-measure the actual result
					-- and let the background rect follow the real (possibly still
					-- too wide) line width, rather than clipping text behind a too
					-- narrow background.
					local target_pixel_width = math.max((available_width - padding * 2) * 0.92, opts.size)
					local target_line_length = target_pixel_width / (0.5 * opts.size)
					local wrapped = wrap_text(main_title, opts, target_line_length)
					title_lines = split(wrapped, '\n')

					-- text_width() returns the width of the longest line for multi-line
					-- text, but we render lines individually below, so measure the max
					-- of the individual lines directly (equivalent, kept explicit here).
					local max_line_width = 0
					for _, line in ipairs(title_lines) do
						max_line_width = math.max(max_line_width, text_width(line, opts))
					end
					rect_ideal_width = round(max_line_width + padding * 2)
				end

				local line_count = #title_lines
				-- The background always matches the real text width (never narrower
				-- than the text), so it's simply the ideal width we just measured.
				local rect_width = rect_ideal_width
				local ax = left_aligned and title_bx - rect_width or title_ax
				local line_height = self.font_size * 1.3
				-- Small safety margin so the border/descenders of the last line
				-- aren't clipped by a background that's exactly text-height.
				local block_height = line_height * line_count + opts.border * 2
				local by = math.max(self.by - margin, title_ay + block_height)
				local title_rect = {ax = ax, ay = title_ay, bx = ax + rect_width, by = by}

				-- Clip must extend to the same bottom edge as the background/text
				-- block, not just the bar's normal single-line height, or extra
				-- wrapped lines get cut off even though the background behind them
				-- was drawn correctly.
				local clip_bx = left_aligned and title_bx or math.min(title_ax + rect_width, title_bx)
				local clip_ax = left_aligned and math.max(title_bx - rect_width, title_ax) or title_ax
				opts.clip = string.format('\\clip(%d, %d, %d, %d)', clip_ax, self.ay, clip_bx, by)

				if options.top_bar_alt_title_place == 'toggle' then
					cursor:zone('primary_down', title_rect, function() self:toggle_title() end)
				end

				ass:rect(title_rect.ax, title_rect.ay, title_rect.bx, title_rect.by, {
					color = bg, opacity = visibility * config.opacity.title, radius = state.radius,
				})
				local align = left_aligned and rect_width <= available_width and 6 or 4
				local x = align == 6 and title_rect.bx - padding or ax + padding

				-- Render each line as its own ASS event with an explicit \pos, rather
				-- than relying on libass to vertically stack a single multi-line
				-- \an4/\an6 event — that combination has had known vertical
				-- positioning bugs, and in practice can render lines bottom-to-top
				-- instead of top-to-bottom.
				-- Lines are centered within the ACTUAL background height (by -
				-- title_ay), not just block_height — for a single line, by is
				-- clamped to the bar's normal full height (self.by - margin),
				-- which is taller than one line_height, so centering on
				-- block_height alone would push the text toward the top instead
				-- of the middle of the visible background.
				local actual_block_height = by - title_ay
				local vertical_offset = (actual_block_height - line_count * line_height) / 2
				for i, line in ipairs(title_lines) do
					local line_y = title_ay + vertical_offset + line_height * (i - 0.5)
					ass:txt(x, line_y, align, line, opts)
				end
				title_ay = by + spacing
			end

			-- Alt title
			if self.alt_title and options.top_bar_alt_title_place == 'below' then
				local font_size = self.font_size * 0.9
				local height = font_size * 1.3
				local by = title_ay + height
				local opts = {
					size = font_size,
					wrap = 2,
					color = bgt,
					border = options.text_border * state.scale,
					border_color = bg,
					opacity = visibility,
				}
				local rect_ideal_width = round(text_width(self.alt_title, opts) + padding * 2)
				local rect_width = math.min(rect_ideal_width, title_bx - title_ax)
				local ax = left_aligned and title_bx - rect_width or title_ax
				local bx = ax + rect_width
				opts.clip = string.format('\\clip(%d, %d, %d, %d)', title_ax, title_ay, bx, by)
				ass:rect(ax, title_ay, bx, by, {
					color = bg, opacity = visibility * config.opacity.title, radius = state.radius,
				})
				local align = left_aligned and rect_ideal_width == rect_width and 6 or 4
				local x = align == 6 and bx - padding or ax + padding
				ass:txt(x, title_ay + height / 2, align, self.alt_title, opts)
				title_ay = by + spacing
			end

			-- Current chapter
			if state.current_chapter then
				local padding_half = round(padding / 2)
				local font_size = self.font_size * 0.8
				local height = font_size * 1.3
				local prefix, postfix = left_aligned and '' or '└ ', left_aligned and ' ┘' or ''
				local text = prefix .. state.current_chapter.index .. ': ' .. state.current_chapter.title .. postfix
				local next_chapter = state.chapters[state.current_chapter.index + 1]
				local chapter_end = next_chapter and next_chapter.time or state.duration or 0
				local remaining_time = ((state.time or 0) - chapter_end) /
					(options.destination_time == 'time-remaining' and 1 or state.speed)
				local remaining_human = format_time(remaining_time, math.abs(remaining_time))
				local opts = {
					size = font_size,
					italic = true,
					wrap = 2,
					color = bgt,
					border = options.text_border * state.scale,
					border_color = bg,
					opacity = visibility * 0.8,
				}
				local remaining_width = timestamp_width(remaining_human, opts)
				local remaining_box_width = remaining_width + padding_half * 2

				-- Title
				local max_bx = title_bx - remaining_box_width - spacing
				local rect_ideal_width = round(text_width(text, opts) + padding * 2)
				local rect_width = math.min(rect_ideal_width, max_bx - title_ax)
				local ax = left_aligned and title_bx - rect_width or title_ax
				local rect = {
					ax = ax,
					ay = title_ay,
					bx = ax + rect_width,
					by = title_ay + height,
				}
				opts.clip = string.format('\\clip(%d, %d, %d, %d)', title_ax, title_ay, rect.bx, rect.by)
				ass:rect(rect.ax, rect.ay, rect.bx, rect.by, {
					color = bg, opacity = visibility * config.opacity.title, radius = state.radius,
				})
				local align = left_aligned and rect_ideal_width == rect_width and 6 or 4
				local x = align == 6 and rect.bx - padding or rect.ax + padding
				ass:txt(x, rect.ay + height / 2, align, text, opts)

				-- Time
				local time_ax = left_aligned and rect.ax - spacing - remaining_box_width or rect.bx + spacing
				local time_bx = time_ax + remaining_box_width
				opts.clip = nil
				ass:rect(time_ax, rect.ay, time_bx, rect.by, {
					color = bg, opacity = visibility * config.opacity.title, radius = state.radius,
				})
				ass:txt(time_ax + padding_half, rect.ay + height / 2, 4, remaining_human, opts)

				-- Click action
				rect.bx = time_bx
				cursor:zone('primary_down', rect, function() mp.command('script-binding uosc/chapters') end)

				title_ay = rect.by + spacing
			end

			-- WsQ: cast as a column of round portraits on the left side, under the title and chapter.
			-- Age on the release day in a badge on the portrait's corner; name and today's age on hover.
			local cast = wsq_vha and wsq_vha.cast or {}
			if #cast > 0 then
				local size = round(self.font_size * 3.2)
				local r = size / 2
				local ring = math.max(1, round(2 * state.scale))
				local gap = round(size * 0.2)
				local badge_size = round(self.font_size * 0.75)
				local cx = round(wsq_left + r + ring + 2 * state.scale)
				-- gap under the cover (or chapter line) so the portraits don't stick to it
				local y = math.max(title_ay, wsq_cover_by or 0) + ring + round(self.font_size * 0.6)
				local max_by = display.height - round(display.height * 0.18)
				local count = 0
				for i = 1, #cast do
					local need = y + (i - 1) * (size + gap) + size
					local more_needed = i < #cast and (size + gap) or 0
					if need + more_needed > max_by and i > 1 then break end
					count = i
				end
				local spec = wsq_spec
				local hovered, hovered_cy
				local function open_menu() mp.command('script-binding uosc/wsq-cast') end
				for i = 1, count do
					local person = cast[i]
					local cy = round(y + (i - 1) * (size + gap) + r)
					local box = {ax = cx - r, ay = cy - r, bx = cx + r, by = cy + r}
					local is_hovered = get_point_to_rectangle_proximity(cursor, box) == 0
					ass:circle(cx, cy, r + ring, {color = 'ffffff', opacity = visibility * (is_hovered and 1 or 0.9)})
					-- age badge on the corner; the photo (an overlay, drawn above the OSD) gets a hole
					-- of the badge's shape so the badge stays on top
					local badge
					if person.age then
						local text = (person.approx and '~' or '') .. person.age
						local bw = math.max(badge_size, round(text_width(text, {size = badge_size, bold = true}) + badge_size * 0.5))
						local bx = round(cx + r * 1.02)
						local by = round(cy + r * 0.95)
						badge = {
							text = text, x = bx, ax = round(bx - bw / 2), ay = round(by - badge_size * 1.1),
							bx = round(bx + bw / 2), by = by, radius = round(badge_size * 0.55),
						}
					end
					if person.photo then
						local cut = ''
						if badge then
							local ox, oy, m = round(cx - r), round(cy - r), math.max(1, round(state.scale))
							cut = string.format('cut%dx%dx%dx%dx%d:', badge.ax - ox - m, badge.ay - oy - m,
								badge.bx - ox + m, badge.by - oy + m, badge.radius + m)
						end
						spec[#spec + 1] = string.format('%d,%d,%d,%d,%.3f,%scircle:%s',
							round(cx - r), round(cy - r), size, size, visibility, cut, person.photo)
					else
						ass:circle(cx, cy, r, {color = bg, opacity = visibility})
						ass:txt(cx, cy, 5, person.name:sub(1, 1):upper(), {
							size = round(size * 0.45), color = fg, opacity = visibility,
						})
					end
					if badge then
						ass:rect(badge.ax, badge.ay, badge.bx, badge.by, {
							color = '000000', opacity = visibility, radius = badge.radius,
						})
						ass:txt(badge.x, (badge.ay + badge.by) / 2, 5, badge.text, {
							size = badge_size, color = 'ffffff', bold = true, opacity = visibility,
						})
					end
					cursor:zone('primary_down', box, open_menu)
					if is_hovered then hovered, hovered_cy = person, cy end
				end
				if count > 0 then
					local hold = {
						ax = round(cx - r - ring), ay = round(y - ring),
						bx = round(cx + r * 1.02 + badge_size * 1.5),
						by = round(y + (count - 1) * (size + gap) + size + ring),
					}
					if #cast > count then hold.by = hold.by + gap + size end
					local h = self.wsq_hold
					self.wsq_hold = h and {
						ax = math.min(h.ax, hold.ax), ay = math.min(h.ay, hold.ay),
						bx = math.max(h.bx, hold.bx), by = math.max(h.by, hold.by),
					} or hold
				end
				local rest = #cast - count
				if rest > 0 then
					local cy = round(y + count * (size + gap) + r * 0.7)
					local mr = round(r * 0.7)
					ass:circle(cx, cy, mr + ring, {color = 'ffffff', opacity = visibility * 0.9})
					ass:circle(cx, cy, mr, {color = bg, opacity = visibility})
					ass:txt(cx, cy, 5, '+' .. rest, {size = round(mr * 0.8), color = fg, opacity = visibility})
					cursor:zone('primary_down', {ax = cx - mr, ay = cy - mr, bx = cx + mr, by = cy + mr}, open_menu)
				end
				if hovered then
					local label = hovered.name
					local today = hovered.birth and wsq_vha.age_now and wsq_vha.age_now(hovered.birth)
					-- the age on the release day is already in the badge: only today's age here
					local info = {}
					if today then info[#info + 1] = 'dziś ' .. today end
					local opts = {size = self.font_size, color = bgt, opacity = visibility}
					local text = label .. (#info > 0 and (' · ' .. table.concat(info, ' · ')) or '')
					local tw = round(text_width(text, opts) + padding * 2)
					local th = round(self.font_size * 1.5)
					local tax = round(cx + r + ring + badge_size * 0.8)
					ass:rect(tax, hovered_cy - th / 2, tax + tw, hovered_cy + th / 2, {
						color = bg, opacity = visibility * config.opacity.title, radius = state.radius,
					})
					ass:txt(tax + padding, hovered_cy, 4, text, opts)
				end
			end
		end
		if #wsq_spec > 0 then wsq_overlay_stage(options.cast_overlay_id, table.concat(wsq_spec, '|')) end
		self.title_by = math.max(title_ay, wsq_cover_by or 0) - 1
	else
		self.title_by = self.ay
	end

	return ass
end

return TopBar
