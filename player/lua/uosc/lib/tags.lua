--[[ WsQ: timeline tags ("chapters 2.0")

Mini-events on the timeline, independent of real chapters.
- Names:   options.tags_config (default ~~/wsq-tags.conf), lines "full name=001"
- Icons:   options.tags_icons folder (default ~~/wsq-tags), files 001.png or [001].png
- Storage: "<video file>.wsqtags" next to the video (wins), or the MKV global tag WSQ_TAGS
- Format:  one tag per line, "HH:MM:SS.mmm=001"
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
			local time_str, code = line:match('^([%d:%.]+)%s*[=%s]%s*(%S+)')
			local time = time_str and parse_time(time_str)
			if time and code then list[#list + 1] = {time = time, code = code} end
		end
	end
	table.sort(list, function(a, b) return a.time < b.time end)
	return list
end

local function serialize_tags()
	local lines = {'# mpv WsQ tags: HH:MM:SS.mmm=code'}
	for _, tag in ipairs(T.list) do lines[#lines + 1] = format_tag_time(tag.time) .. '=' .. tag.code end
	return table.concat(lines, '\n') .. '\n'
end

-- key = {default, min, max}
local STYLE_KEYS = {
	icon_scale = {1, 0.2, 5}, time_scale = {1, 0.2, 5}, hover_time_scale = {1, 0.2, 5}, name_scale = {1, 0.2, 5},
	-- expanded timeline height as % of the window height (0 = fixed size from uosc.conf), clamped to px
	timeline_auto_pct = {5, 0, 30}, timeline_auto_min = {24, 8, 400}, timeline_auto_max = {96, 8, 400},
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
	T.style = style
	if changed and Elements then Elements:maybe('timeline', 'update_dimensions') end
	request_render()
end

function T.load_config()
	T.names, T.name_by_code, T.icon_cache = {}, {}, {}
	local text = read_all(expand(options.tags_config))
	if not text then return end
	text = text:gsub('^\239\187\191', '') -- UTF-8 BOM
	for line in (text .. '\n'):gmatch('([^\r\n]*)\r?\n') do
		line = trim(line)
		if line ~= '' and not line:match('^[#;]') then
			local name, code = line:match('^(.-)%s*=%s*(%S+)$')
			if name and name ~= '' then
				T.names[#T.names + 1] = {name = name, code = code}
				T.name_by_code[code] = name
			end
		end
	end
end

---@param code string
function T.name(code) return T.name_by_code[code] or code end

---@param code string
function T.icon(code)
	if T.icon_cache[code] == nil then
		local dir = expand(options.tags_icons)
		local found = false
		for _, file in ipairs({code .. '.png', '[' .. code .. '].png'}) do
			local path = join_path(dir, file)
			if file_exists(path) then found = path break end
		end
		T.icon_cache[code] = found
	end
	return T.icon_cache[code]
end

local function metadata_tags()
	local meta = mp.get_property_native('metadata') or {}
	for key, value in pairs(meta) do
		if type(key) == 'string' and key:lower() == 'wsq_tags' then return value end
	end
end

function T.load_for_file()
	T.list, T.source, T.sidecar = {}, nil, nil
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

---@param code string
function T.add(code, time)
	time = time or state.time or mp.get_property_native('time-pos')
	if not time then return end
	T.list[#T.list + 1] = {time = time, code = code}
	table.sort(T.list, function(a, b) return a.time < b.time end)
	if T.save() then mp.osd_message('Tag: ' .. T.name(code) .. ' @ ' .. format_tag_time(time)) end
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
	if T.save() then mp.osd_message('Usunięto tag: ' .. T.name(tag.code) .. ' @ ' .. format_tag_time(tag.time)) end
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
		mp.osd_message('Tagi: nie znaleziono mkvextract/mkvpropedit (MKVToolNix w PATH albo tags_mkvtoolnix)', 5)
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

function T.open_menu()
	T.load_config()
	T.load_style()
	local items = {}
	if #T.names == 0 then
		items[#items + 1] = {
			title = 'Brak nazw w ' .. options.tags_config, hint = 'pełna nazwa=001', selectable = false, muted = true,
		}
	end
	for _, entry in ipairs(T.names) do
		items[#items + 1] = {
			title = entry.name, hint = entry.code, value = {'script-message-to', 'uosc', 'wsq-tag-add', entry.code},
		}
	end
	local list_items = {}
	for _, tag in ipairs(T.list) do
		list_items[#list_items + 1] = {
			title = T.name(tag.code), hint = format_tag_time(tag.time),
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
	T.clear_overlay()
end)
mp.register_script_message('wsq-tag-add', function(code) T.add(code) end)
mp.register_script_message('wsq-tag-remove', function() T.remove_nearest() end)
mp.register_script_message('wsq-tag-save-mkv', function() T.save_to_mkv() end)
mp.register_script_message('wsq-tag-menu', function() T.open_menu() end)
mp.add_key_binding('t', 'wsq-tags', function() T.open_menu() end)

T.load_config()
T.load_style()
