--[[ WsQ: timeline tags ("chapters 2.0")

Mini-events on the timeline, independent of real chapters.
- Names:   options.tags_config (default ~~/wsq-tags.conf), one entry per line:
             display name = usable name = icon file [= group]   (e.g. "Pocałunek = pocalunek = [003b].png = A")
           Overlapping pictograms are grouped on the timeline only with ones of the same group.
           A group that is a number is its importance level (1 = most important).
           "! priorytet = A, B" - group A is more important: where groups would cover each other,
           A keeps its pictogram and B shows only the number of its tags.
             display name = code                        (old form: usable name and icon are the code)
           Several entries may share a display or usable name with different icons.
- Icons:   options.tags_icons folder (default ~~/wsq-tags); icon file as written, or <name>.png, [<name>].png
- Storage: "<video file>.wsqtags" next to the video (wins), or the MKV global tag WSQ_TAGS
- Format:  one tag per line, "HH:MM:SS.mmm=usable|icon" ("|icon" optional, old "HH:MM:SS.mmm=001" still read)
]]

wsq_tags = {
	list = {}, -- {time = number, code = string}, sorted by time
	names = {}, -- {name = string, code = string} in config order
	name_by_code = {},
	source = nil, -- 'file'|'mkv'|nil
	sidecar = nil, -- path of the sidecar file for the current video
	icon_cache = {}, -- code -> expanded path|false
	overlay_spec = '',
	-- Sizes from options.tags_style (default ~~/wsq-tags-style.conf), 1 = default
	style = nil,
}

local T = wsq_tags

local function expand(path) return mp.command_native({'expand-path', path}) end

local function file_exists(path)
	local info = utils.file_info(path)
	return info and info.is_file
end

local function read_all(path)
	local f = io.open(path, 'rb')
	if not f then return nil end
	local data = f:read('*all')
	f:close()
	return data
end

---@param str string
local function parse_time(str)
	local h, m, s = str:match('^(%d+):(%d+):(%d+%.?%d*)$')
	if h then return tonumber(h) * 3600 + tonumber(m) * 60 + tonumber(s) end
	m, s = str:match('^(%d+):(%d+%.?%d*)$')
	if m then return tonumber(m) * 60 + tonumber(s) end
	return tonumber(str)
end

---@param seconds number
local function format_tag_time(seconds)
	local ms = math.floor(seconds * 1000 + 0.5)
	local h, m = math.floor(ms / 3600000), math.floor(ms / 60000) % 60
	return string.format('%02d:%02d:%02d.%03d', h, m, math.floor(ms / 1000) % 60, ms % 1000)
end

---@param text string
local function parse_tags(text)
	local list = {}
	for line in (text .. '\n'):gmatch('([^\r\n]*)\r?\n') do
		line = trim(line)
		if line ~= '' and not line:match('^[#;]') then
			local time_str, rest = line:match('^([%d:%.]+)%s*[=%s]%s*(.-)%s*$')
			local time = time_str and parse_time(time_str)
			if time and rest and rest ~= '' then
				local usable, icon = rest:match('^(.-)%s*|%s*(.-)$')
				usable = usable or rest
				if icon == '' then icon = nil end
				list[#list + 1] = {time = time, code = usable, icon = icon}
			end
		end
	end
	table.sort(list, function(a, b) return a.time < b.time end)
	return list
end

local function serialize_tags()
	local lines = {'# mpv WsQ tags: HH:MM:SS.mmm=usable name|icon file'}
	for _, tag in ipairs(T.list) do
		lines[#lines + 1] = format_tag_time(tag.time) .. '=' .. tag.code .. (tag.icon and ('|' .. tag.icon) or '')
	end
	return table.concat(lines, '\n') -- no empty line at the end
end

-- key = {default, min, max}
local STYLE_KEYS = {
	icon_scale = {1, 0.2, 5}, time_scale = {1, 0.2, 5}, hover_time_scale = {1, 0.2, 5}, name_scale = {1, 0.2, 5},
	-- expanded timeline height as % of the window height (0 = fixed size from uosc.conf), clamped to px
	timeline_auto_pct = {5, 0, 30}, timeline_auto_min = {24, 8, 400}, timeline_auto_max = {96, 8, 400},
	-- minimum height of the expanded timeline when the file has tags (0 = off)
	timeline_tags_min = {36, 0, 400},
	-- pictogram size in the tag picker (t), px before uosc scale
	picker_size = {56, 16, 256},
	-- tags closer than this many icon widths to a group's first one join the group (0 = never group)
	group_distance = {1, 0, 3},
	-- how much of a pictogram's width may be covered by a neighbour (icons have transparent margins)
	icon_overlap = {0.35, 0, 0.9},
	-- size of the smaller pictogram shown for a group of tags (x pictogram size)
	mini_icon_scale = {0.6, 0.3, 1},
}

function T.load_style()
	local style = {}
	for key, spec in pairs(STYLE_KEYS) do style[key] = spec[1] end
	local text = read_all(expand(options.tags_style))
	if text then
		for line in (text .. '\n'):gmatch('([^\r\n]*)\r?\n') do
			local key, value = line:match('^%s*([%w_]+)%s*=%s*([%d%.]+)')
			local spec = key and STYLE_KEYS[key]
			if spec and tonumber(value) then style[key] = clamp(spec[2], tonumber(value), spec[3]) end
		end
	end
	local changed = not T.style or T.style.timeline_auto_pct ~= style.timeline_auto_pct
		or T.style.timeline_auto_min ~= style.timeline_auto_min or T.style.timeline_auto_max ~= style.timeline_auto_max
		or T.style.timeline_tags_min ~= style.timeline_tags_min
	T.style = style
	if changed and Elements then Elements:maybe('timeline', 'update_dimensions') end
	request_render()
end

function T.load_config()
	T.names, T.icon_cache, T.priorities, T.priority_list = {}, {}, {}, {}
	T.max_level = 0
	local text = read_all(expand(options.tags_config))
	if not text then return end
	text = text:gsub('^\239\187\191', '') -- UTF-8 BOM
	for line in (text .. '\n'):gmatch('([^\r\n]*)\r?\n') do
		line = trim(line)
		local prio = line:match('^!%s*[Pp]riory?tet%s*=%s*(.*)$') or line:match('^!%s*[Pp]riority%s*=%s*(.*)$')
		if prio then
			-- "! priorytet = A, B, C": A most important
			for group in prio:gmatch('[^,>]+') do
				group = trim(group)
				if group ~= '' and not T.priorities[group] then
					T.priorities[group] = #(T.priority_list or {}) + 1
					T.priority_list = T.priority_list or {}
					T.priority_list[#T.priority_list + 1] = group
				end
			end
		elseif line ~= '' and not line:match('^[#;]') then
			local parts = split(line, '%s*=%s*')
			for i, part in ipairs(parts) do parts[i] = trim(part) end
			local display, usable, icon, group
			if #parts >= 3 then
				display, usable, icon, group = parts[1], parts[2], parts[3], parts[4]
			elseif #parts == 2 then
				display, usable, icon = parts[1], parts[2], parts[2]
			end
			if display and display ~= '' and usable and usable ~= '' then
				local level = tonumber(group or '')
				if level then T.max_level = math.max(T.max_level or 0, level) end
				T.names[#T.names + 1] = {
					name = display, code = usable, icon = icon ~= '' and icon or usable, group = group or '',
				}
			end
		end
	end
end

-- Config entry for a tag: same usable name and icon, else the first with that usable name.
local function entry_of(tag)
	local first
	for _, entry in ipairs(T.names) do
		if entry.code == tag.code then
			if not tag.icon or entry.icon == tag.icon then return entry end
			first = first or entry
		end
	end
	return first
end

---@param tag {code: string, icon?: string}
function T.group(tag)
	local entry = entry_of(tag)
	return entry and entry.group or ''
end

-- Rank of a group: 1 = most important ("! priorytet = ..." in wsq-tags.conf); groups not
-- listed come after the listed ones, tags without a group last.
-- A group named with a number is its importance level directly ("... = [005].png = 1": 1 = most
-- important).
function T.priority(group)
	local list = T.priority_list or {}
	if T.priorities and T.priorities[group] then return T.priorities[group] end
	local level = tonumber(group)
	if level then return level end
	local last = math.max(#list, T.max_level or 0)
	return group == '' and last + 2 or last + 1
end

-- Whether importance is set at all ("! priorytet" line or numeric groups)
function T.has_priority()
	return (T.priority_list and #T.priority_list > 0) or (T.max_level or 0) > 0
end

---@param tag {code: string, icon?: string}
function T.name(tag)
	local entry = entry_of(tag)
	return entry and entry.name or tag.code
end

---@param icon string file name (with or without extension) or a bare name
function T.placeholder_path()
	local own = join_path(expand(options.tags_icons), 'placeholder.png')
	if file_exists(own) then return own end
	local shipped = expand('~~exe_dir/uosc/wsq-placeholder.png')
	if file_exists(shipped) then return shipped end
	return false
end

function T.icon_path(icon)
	if not icon or icon == '' then return false end
	if T.icon_cache[icon] == nil then
		local dir = expand(options.tags_icons)
		local found = false
		local candidates = {icon}
		if not icon:lower():match('%.[%a]+$') then
			candidates = {icon .. '.png', '[' .. icon .. '].png', icon .. '.jpg', icon .. '.webp'}
		end
		for _, file in ipairs(candidates) do
			local path = file:match('^%a:[/\\]') and file or join_path(dir, file)
			if file_exists(path) then found = path break end
		end
		-- a pictogram that isn't there (yet): the temporary road works sign
		if not found then found = T.placeholder_path() end
		T.icon_cache[icon] = found
	end
	return T.icon_cache[icon]
end

---@param tag {code: string, icon?: string}
function T.icon(tag)
	local entry = entry_of(tag)
	return T.icon_path(tag.icon or (entry and entry.icon) or tag.code)
end

local function metadata_tags()
	local meta = mp.get_property_native('metadata') or {}
	for key, value in pairs(meta) do
		if type(key) == 'string' and key:lower() == 'wsq_tags' then return value end
	end
end

local function refresh_timeline_size()
	if Elements then Elements:maybe('timeline', 'update_dimensions') end
end
T.refresh_timeline_size = refresh_timeline_size

function T.load_for_file()
	T.list, T.source, T.sidecar = {}, nil, nil
	T.icon_cache = {}
	local path = mp.get_property_native('path')
	if path and not is_protocol(path) then
		T.sidecar = mp.command_native({'normalize-path', path}) .. '.wsqtags'
		local text = read_all(T.sidecar)
		if text then
			T.list, T.source = parse_tags(text), 'file'
		end
	end
	if not T.source then
		local text = metadata_tags()
		if text then T.list, T.source = parse_tags(text), 'mkv' end
	end
	refresh_timeline_size()
	request_render()
end

function T.save()
	if not T.sidecar then
		mp.osd_message('Tagi: tego źródła nie da się zapisać (to nie plik lokalny)')
		return false
	end
	if #T.list == 0 and T.source ~= 'file' then return true end
	local f = io.open(T.sidecar, 'wb')
	if not f then
		mp.osd_message('Tagi: nie mogę zapisać ' .. T.sidecar)
		return false
	end
	f:write(serialize_tags())
	f:close()
	T.source = 'file'
	return true
end

-- New section (kind of tag): asks for the main (display) name and the pictogram's file name,
-- adds "name = usable = file" to wsq-tags.conf (usable = the file name without extension) and puts
-- such a tag at the current moment. When the pictogram file doesn't exist, it is created as a copy
-- of the placeholder (road works sign, uosc/wsq-placeholder.png), ready to be overwritten.
function T.new_section()
	local time = state.time or mp.get_property_native('time-pos')
	local ok, input = pcall(require, 'mp.input')
	if not ok then
		mp.osd_message('Tagi: brak modułu mp.input')
		return
	end
	local function clean(text) return trim((trim(text or ''):gsub('[=|]', ' '))) end
	input.get({
		prompt = 'Nazwa główna: ',
		submit = function(text)
			input.terminate()
			local name = clean(text)
			if name == '' then return end
			local suggested = name:lower():gsub('%s+', '_') .. '.png'
			mp.add_timeout(0.05, function()
				input.get({
					prompt = 'Nazwa pliku ikony: ',
					default_text = suggested,
					cursor_position = #suggested - 3,
					submit = function(file_text)
						input.terminate()
						local file = clean(file_text)
						if file == '' then file = suggested end
						if not file:lower():match('%.[%a]+$') then file = file .. '.png' end
						local usable = file:gsub('%.[%a]+$', '')
						T.add_section(name, usable, file, time)
					end,
				})
			end)
		end,
	})
end

function T.add_section(name, usable, file, time)
	-- the section's own pictogram file, a copy of the placeholder, ready to be overwritten
	local dir = expand(options.tags_icons)
	local target = file:match('^%a:[/\\]') and file or join_path(dir, file)
	local created = false
	if not file_exists(target) then
		if not utils.file_info(dir) then
			if state.platform == 'windows' then
				mp.command_native({name = 'subprocess', args = {'cmd', '/c', 'mkdir', dir}, playback_only = false, capture_stdout = true})
			else
				mp.command_native({name = 'subprocess', args = {'mkdir', '-p', dir}, playback_only = false})
			end
		end
		local placeholder = T.placeholder_path()
		local data = placeholder and read_all(placeholder)
		local f = data and io.open(target, 'wb')
		if f then
			f:write(data)
			f:close()
			created = true
		end
	end
	local exists = false
	for _, entry in ipairs(T.names or {}) do
		if entry.code == usable then exists = true end
	end
	if not exists then
		local path = expand(options.tags_config)
		local old = read_all(path)
		local f = io.open(path, 'ab')
		if not f then
			mp.osd_message('Tagi: nie mogę zapisać ' .. path)
			return
		end
		-- new line after the last one, without leaving an empty line at the end
		if old and old ~= '' and not old:match('\n$') then f:write('\r\n') end
		f:write(name .. ' = ' .. usable .. ' = ' .. file)
		f:close()
		T.load_config()
	end
	T.add(usable, file, time)
	T.icon_cache = {}
	mp.osd_message('Nowa sekcja: ' .. name .. ' (' .. file .. ')' .. (created and ' - ikona tymczasowa, podmień plik' or ''), 4)
end

-- Writes the tags saved in the MKV (WSQ_TAGS) to the file next to the video; an existing
-- file is kept as .wsqtags.bak.
function T.extract_from_mkv()
	local text = metadata_tags()
	if not text then
		mp.osd_message('Tagi: w tym pliku nie ma tagów zapisanych w MKV (WSQ_TAGS)', 4)
		return
	end
	if not T.sidecar then
		mp.osd_message('Tagi: to nie jest plik lokalny')
		return
	end
	local old = read_all(T.sidecar)
	if old then
		local b = io.open(T.sidecar .. '.bak', 'wb')
		if b then
			b:write(old)
			b:close()
		end
	end
	T.list, T.source = parse_tags(text), 'mkv'
	if T.save() then
		mp.osd_message('Tagi wyciągnięte z MKV do pliku obok filmu (' .. #T.list .. ')'
			.. (old and ', poprzedni plik: .wsqtags.bak' or ''), 4)
	end
	refresh_timeline_size()
	request_render()
end

---@param code string usable name
---@param icon? string icon file
function T.add(code, icon, time)
	time = time or state.time or mp.get_property_native('time-pos')
	if not time then return end
	if icon == '' then icon = nil end
	local tag = {time = time, code = code, icon = icon}
	T.list[#T.list + 1] = tag
	table.sort(T.list, function(a, b) return a.time < b.time end)
	refresh_timeline_size()
	if T.save() then mp.osd_message('Tag: ' .. T.name(tag) .. ' @ ' .. format_tag_time(time)) end
	request_render()
end

function T.nearest(time, max_delta)
	local best, best_index, best_delta = nil, nil, max_delta or math.huge
	for i, tag in ipairs(T.list) do
		local delta = math.abs(tag.time - time)
		if delta <= best_delta then best, best_index, best_delta = tag, i, delta end
	end
	return best, best_index
end

function T.remove_nearest()
	local time = state.time or mp.get_property_native('time-pos') or 0
	local tag, index = T.nearest(time, 3)
	if not tag then
		mp.osd_message('Tagi: brak tagu w promieniu 3 s')
		return
	end
	table.remove(T.list, index)
	refresh_timeline_size()
	if T.save() then mp.osd_message('Usunięto tag: ' .. T.name(tag) .. ' @ ' .. format_tag_time(tag.time)) end
	request_render()
end

-- Writes the tags into the MKV as the global tag WSQ_TAGS with mkvpropedit (no remux).
-- Other global tags are kept; track/chapter tags are not touched.
function T.save_to_mkv()
	local path = mp.get_property_native('path')
	if not path or is_protocol(path) or not path:lower():match('%.mk[av3d]+$') then
		mp.osd_message('Tagi: zapis do MKV działa tylko dla lokalnych plików .mkv/.mka')
		return
	end
	path = mp.command_native({'normalize-path', path})
	local tool_dir = options.tags_mkvtoolnix ~= '' and expand(options.tags_mkvtoolnix) or nil
	if not tool_dir and state.platform == 'windows' then
		-- not set: the usual install folders (or MKVToolNix next to mpv-wsq.exe)
		local candidates = {
			(os.getenv('ProgramFiles') or 'C:\\Program Files') .. '\\MKVToolNix',
			(os.getenv('ProgramFiles(x86)') or 'C:\\Program Files (x86)') .. '\\MKVToolNix',
			(os.getenv('LOCALAPPDATA') or '') .. '\\Programs\\MKVToolNix',
			expand('~~exe_dir/MKVToolNix'),
		}
		for _, dir in ipairs(candidates) do
			local info = utils.file_info(join_path(dir, 'mkvpropedit.exe'))
			if info and info.is_file then
				tool_dir = dir
				break
			end
		end
	end
	local function tool(name)
		if not tool_dir then return name end
		return join_path(tool_dir, name .. (state.platform == 'windows' and '.exe' or ''))
	end
	local tmp_dir = os.getenv('TEMP') or os.getenv('TMP') or '/tmp'
	local old_xml_path = join_path(tmp_dir, 'mpv-wsq-tags-old.xml')
	local new_xml_path = join_path(tmp_dir, 'mpv-wsq-tags-new.xml')
	os.remove(old_xml_path)

	local function run(args)
		return mp.command_native({
			name = 'subprocess', args = args, playback_only = false,
			capture_stdout = true, capture_stderr = true,
		})
	end

	-- Existing tags (mkvextract exits with 0 and writes nothing when there are none)
	local res = run({tool('mkvextract'), path, 'tags', old_xml_path})
	if not res or res.error_string == 'init' then
		mp.osd_message('Tagi: nie znaleziono MKVToolNix - ustaw tags_mkvtoolnix=<folder MKVToolNix> w script-opts\\uosc.conf', 6)
		return
	end
	local old = read_all(old_xml_path) or ''

	-- Keep only global <Tag> blocks (no *UID targets), without an old WSQ_TAGS
	local blocks = {}
	for block in old:gmatch('<Tag>(.-)</Tag>') do
		local targets = block:match('<Targets>(.-)</Targets>') or ''
		if not targets:match('UID>') then
			block = block:gsub('%s*<Simple>%s*<Name>WSQ_TAGS</Name>.-</Simple>', '')
			if block:match('<Simple>') then blocks[#blocks + 1] = block end
		end
	end
	local function xml_escape(s) return (s:gsub('&', '&amp;'):gsub('<', '&lt;'):gsub('>', '&gt;')) end
	local wsq = '<Simple><Name>WSQ_TAGS</Name><String>' .. xml_escape(serialize_tags()) .. '</String></Simple>'
	if #T.list > 0 then
		blocks[#blocks + 1] = '<Targets><TargetTypeValue>50</TargetTypeValue></Targets>' .. wsq
	end
	local xml = '<?xml version="1.0" encoding="UTF-8"?>\n<!DOCTYPE Tags SYSTEM "matroskatags.dtd">\n<Tags>\n'
	for _, block in ipairs(blocks) do xml = xml .. '<Tag>' .. block .. '</Tag>\n' end
	xml = xml .. '</Tags>\n'
	local f = io.open(new_xml_path, 'wb')
	if not f then
		mp.osd_message('Tagi: nie mogę zapisać pliku tymczasowego')
		return
	end
	f:write(xml)
	f:close()

	res = run({tool('mkvpropedit'), path, '--tags', 'global:' .. new_xml_path})
	os.remove(old_xml_path)
	os.remove(new_xml_path)
	if res and res.status == 0 then
		mp.osd_message('Tagi zapisane w MKV (' .. #T.list .. ')')
	else
		msg.error('mkvpropedit: ' .. tostring(res and (res.stdout or '') .. (res.stderr or '')))
		mp.osd_message('Tagi: mkvpropedit zwrócił błąd, szczegóły w konsoli', 5)
	end
end

function T.open_list_menu()
	local items = {}
	for _, tag in ipairs(T.list) do
		items[#items + 1] = {
			title = T.name(tag), hint = format_tag_time(tag.time), wsq_image = T.icon(tag) or nil,
			value = {'seek', tostring(tag.time), 'absolute+exact'},
		}
	end
	if #items == 0 then items[1] = {title = 'Brak tagów w tym pliku', selectable = false, muted = true} end
	open_command_menu({type = 'wsq_tags_list', title = 'Tagi w tym pliku', items = items})
end

function T.open_menu()
	T.load_config()
	T.load_style()
	if options.tags_picker == 'icons' then
		if Elements.wsq_tag_picker then
			Elements.wsq_tag_picker:close()
		else
			if Menu:is_open() then Menu:close(true) end
			require('elements/WsqTagPicker'):new() -- Element:init() adds itself to Elements
		end
		return
	end
	local items = {}
	if #T.names == 0 then
		items[#items + 1] = {
			title = 'Brak nazw w ' .. options.tags_config, hint = 'nazwa = użytkowa = ikona.png', selectable = false,
			muted = true,
		}
	end
	for _, entry in ipairs(T.names) do
		items[#items + 1] = {
			title = entry.name, hint = entry.code ~= entry.name and entry.code or nil,
			wsq_image = T.icon_path(entry.icon) or nil,
			value = {'script-message-to', 'uosc', 'wsq-tag-add', entry.code, entry.icon or ''},
		}
	end
	local list_items = {}
	for _, tag in ipairs(T.list) do
		list_items[#list_items + 1] = {
			title = T.name(tag), hint = format_tag_time(tag.time), wsq_image = T.icon(tag) or nil,
			value = {'seek', tostring(tag.time), 'absolute+exact'},
		}
	end
	local tail = {
		{title = 'Usuń najbliższy tag (±3 s)', value = {'script-message-to', 'uosc', 'wsq-tag-remove'}},
		{title = 'Tagi w tym pliku', hint = tostring(#T.list), items = list_items},
		{title = 'Zapisz tagi do MKV (bez remuxu)', value = {'script-message-to', 'uosc', 'wsq-tag-save-mkv'}},
	}
	if #items > 0 then items[#items].separator = true end
	for _, item in ipairs(tail) do items[#items + 1] = item end
	open_command_menu({type = 'wsq_tags', title = 'Dodaj tag @ ' .. format_tag_time(state.time or 0), items = items})
end

-- One composed image overlay per id (wsq-icons command); only sent when it changes.
local overlay_specs = {}
---@param id number
---@param spec string
function wsq_overlay(id, spec)
	if (overlay_specs[id] or '') == spec then return end
	overlay_specs[id] = spec
	mp.commandv('wsq-icons', tostring(id), spec)
end

-- During render() the elements stage their specs; render() sends them once per frame,
-- so an element that is not rendered (hidden) clears its overlay automatically.
wsq_frame = nil
function wsq_overlay_stage(id, spec)
	if wsq_frame then wsq_frame[id] = spec else wsq_overlay(id, spec) end
end

---@param spec string
function T.set_overlay(spec) wsq_overlay_stage(options.tags_overlay_id, spec) end

function T.clear_overlay() T.set_overlay('') end

mp.register_event('file-loaded', function()
	T.load_style()
	T.load_for_file()
end)
mp.register_script_message('wsq-tag-reload-style', function() T.load_style() end)
mp.register_event('end-file', function()
	T.list, T.source, T.sidecar = {}, nil, nil
	refresh_timeline_size()
	T.clear_overlay()
end)
mp.register_script_message('wsq-tag-add', function(code, icon) T.add(code, icon) end)
mp.register_script_message('wsq-tag-remove', function() T.remove_nearest() end)
mp.register_script_message('wsq-tag-save-mkv', function() T.save_to_mkv() end)
mp.register_script_message('wsq-tag-menu', function() T.open_menu() end)
mp.add_key_binding('t', 'wsq-tags', function() T.open_menu() end)

T.load_config()
T.load_style()

-- Which tags the timeline shows: 'all', '2' (importance 1-2) or '1' (importance 1 only).
-- Switched by the "wsq-tags" controls button (user-data/wsq/tag-level), remembered in
-- ~~/wsq-tags-filter.txt.
T.level_filter = 'all'
do
	local saved = read_all(expand('~~/wsq-tags-filter.txt'))
	saved = saved and saved:match('^%s*(%S+)')
	if saved == '1' or saved == '2' or saved == 'all' then T.level_filter = saved end
end
function T.visible(tag)
	if T.level_filter == 'all' then return true end
	return T.priority(T.group(tag)) <= tonumber(T.level_filter)
end
mp.set_property('user-data/wsq/tag-level', T.level_filter)
mp.observe_property('user-data/wsq/tag-level', 'native', function(_, value)
	if value ~= '1' and value ~= '2' and value ~= 'all' then return end
	if value ~= T.level_filter then
		T.level_filter = value
		local f = io.open(expand('~~/wsq-tags-filter.txt'), 'w')
		if f then
			f:write(value, '\n')
			f:close()
		end
	end
	request_render()
end)
