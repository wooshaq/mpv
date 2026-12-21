--[[ WsQ: cast (actresses) of the current video from the user's Video Hub App (VHA WsQ) data.

Read only, nothing is written back. Files (in VHA's settings folder, default %APPDATA%\video-hub-app-2):
- settings.json            -> appState.currentVhaFile (the open hub) unless options.vha_hub is set
- <hub>.vha2               -> images[] (inputSource, partialPath, fileName, tags), inputDirs, folderTags
- tag-library.json         -> tag tree; descendants of a node with `people: true` are persons
- wsq-online/people.json   -> per person tag: manual.birth|profile.birth, manual.photo|photo, filmography
- wsq-online/r18-cache.json-> per code: release date
Age = age on the release date, computed the same way as VHA WsQ does.
]]

wsq_vha = {cast = {}, cast_path = nil}

local V = wsq_vha
local cache = {} -- path -> {mtime, size, data}

local function read_json(path)
	if not path or path == '' then return nil end
	local info = utils.file_info(path)
	if not info or not info.is_file then return nil end
	local c = cache[path]
	if c and c.mtime == info.mtime and c.size == info.size then return c.data end
	local f = io.open(path, 'rb')
	if not f then return nil end
	local text = f:read('*all')
	f:close()
	text = text:gsub('^\239\187\191', '')
	local data = utils.parse_json(text)
	cache[path] = {mtime = info.mtime, size = info.size, data = data}
	return data, true
end

local function norm_path(p)
	return (p or ''):gsub('\\', '/'):gsub('/+', '/'):gsub('/$', ''):lower()
end

local CODE_SKIP = {
	H = 1, X = 1, HEVC = 1, AVC = 1, AAC = 1, AC = 1, DTS = 1, MP = 1, FLAC = 1, DDP = 1, DD = 1, EAC = 1, CH = 1,
	BIT = 1, HDR = 1, FPS = 1, VP = 1, AV = 1, S = 1, E = 1, PART = 1, CD = 1, DISC = 1, VOL = 1, EP = 1,
}

-- Same rule as VHA WsQ: 2-6 letters (not preceded by a letter/digit) + optional dash + 2-5 digits,
-- skipping codec/format words.
function V.code_of(name)
	local s = ' ' .. (name or '')
	local init = 1
	while true do
		local a, _, letters, digits = s:find('([A-Za-z]+)%-?(%d+)', init)
		if not a then return nil end
		local before = s:sub(a - 1, a - 1)
		if #letters >= 2 and #letters <= 6 and #digits >= 2 and #digits <= 5 and not before:match('%w')
			and not CODE_SKIP[letters:upper()] then
			return letters:upper() .. '-' .. digits
		end
		init = a + 1
	end
end

--[[ Code of the video that is playing. The MKV's own title (metadata) wins over the file name when both
have a code and they differ: the title and the cover shown come from the file itself, while a file name can
be a leftover (e.g. a file named BBI-099 that holds MEYD-719). Returns code, from_title, file_code. ]]
function V.current_code(path)
	local file_code = V.code_of((path or ''):match('[^/\\]+$') or path or '')
	local title = mp.get_property_native('metadata/by-key/title') or mp.get_property_native('metadata/by-key/TITLE')
	local title_code = title and V.code_of(title)
	if title_code and (not file_code or title_code ~= file_code) then
		return title_code, true, file_code
	end
	return file_code, false, file_code
end

local function padded(code)
	if not code then return nil end
	local p, n = code:match('^(%u+)%-(%d+)$')
	return p and (p .. '-' .. string.format('%03d', tonumber(n))) or code
end

local function settings_dir()
	if options.vha_settings ~= '' then return mp.command_native({'expand-path', options.vha_settings}) end
	local appdata = os.getenv('APPDATA')
	return appdata and join_path(appdata, 'video-hub-app-2') or nil
end

-- Hub index: normalized full path -> image, code -> image (first one)
local hub_index = {path = nil, mtime = nil, by_path = {}, by_code = {}, folder_tags = {}}

local function load_hub(dir)
	local hub = options.vha_hub ~= '' and mp.command_native({'expand-path', options.vha_hub}) or nil
	if not hub then
		local settings = read_json(join_path(dir, 'settings.json'))
		hub = settings and settings.appState and settings.appState.currentVhaFile
	end
	if not hub or hub == '' then return nil end
	local data, fresh = read_json(hub)
	if not data then return nil end
	if fresh or hub_index.path ~= hub then
		local by_path, by_code = {}, {}
		local dirs = data.inputDirs or {}
		for _, img in ipairs(data.images or {}) do
			if img.cleanName ~= '*FOLDER*' and img.fileName then
				local base = dirs[tostring(img.inputSource)] or dirs[img.inputSource]
				if base and base.path then
					by_path[norm_path(base.path .. '/' .. (img.partialPath or '') .. '/' .. img.fileName)] = img
				end
				local code = V.code_of(img.fileName)
				if code and not by_code[padded(code)] then by_code[padded(code)] = img end
			end
		end
		hub_index = {path = hub, by_path = by_path, by_code = by_code, folder_tags = data.folderTags or {}}
	end
	return hub_index
end

local function person_set(dir)
	local lib = read_json(join_path(dir, 'tag-library.json'))
	local persons, nodes = {}, {}
	local function walk(list, in_people)
		for _, node in ipairs(list or {}) do
			if node.type ~= 'separator' and node.name then
				nodes[node.name] = node
				if in_people then persons[node.name] = true end
				walk(node.children, in_people or node.people)
			end
		end
	end
	walk(lib and lib.roots)
	return persons, nodes
end

-- name key that ignores romanization differences: Goto / Gotou / Gotoh / Gotō, order of given name and surname, case
local function name_key(name)
	if type(name) ~= 'string' or name == '' then return nil end
	local words = {}
	for w in name:lower():gsub('ō', 'o'):gsub('ū', 'u'):gmatch('[%w]+') do
		w = w:gsub('ou', 'o'):gsub('oo', 'o'):gsub('uu', 'u'):gsub('oh$', 'o')
		words[#words + 1] = w
	end
	if #words == 0 then return nil end
	table.sort(words)
	return table.concat(words, ' ')
end

-- every key under which a person tag can turn up a second time
local function person_keys(tag, node, person, photo)
	local keys = {}
	local function add(k) if k then keys[#keys + 1] = k end end
	add(name_key(tag) and 'n:' .. name_key(tag))
	local profile = person and person.profile or {}
	for _, list in ipairs({node and node.aliases, profile.aliases}) do
		if type(list) == 'table' then
			for _, a in ipairs(list) do add(name_key(a) and 'n:' .. name_key(a)) end
		end
	end
	if profile.r18Id and profile.r18Id ~= 0 and profile.r18Id ~= '' then add('r18:' .. tostring(profile.r18Id)) end
	if type(profile.kanji) == 'string' and profile.kanji ~= '' then add('k:' .. profile.kanji) end
	if type(profile.photoUrl) == 'string' and profile.photoUrl ~= '' then add('u:' .. profile.photoUrl) end
	if photo then add('p:' .. norm_path(photo)) end
	return keys
end

local function effective_tags(img, folder_tags, nodes)
	local list, seen = {}, {}
	for _, tag in ipairs(img.tags or {}) do
		if not seen[tag] then seen[tag] = true list[#list + 1] = tag end
	end
	local parts = {}
	for part in (img.partialPath or ''):gmatch('[^/]+') do parts[#parts + 1] = part end
	local folder = ''
	for i, part in ipairs(parts) do
		folder = folder .. '/' .. part
		local distance = #parts - i + 1
		for _, tag in ipairs(folder_tags[folder] or {}) do
			local inherit = nodes[tag] and nodes[tag].inherit
			if not seen[tag] and (inherit == nil or distance <= inherit) then
				seen[tag] = true
				list[#list + 1] = tag
			end
		end
	end
	return list
end

local function date_parts(str)
	local y, m, d = tostring(str or ''):match('^(%d%d%d%d)%-?(%d?%d?)%-?(%d?%d?)')
	if not y then return nil end
	return tonumber(y), tonumber(m), tonumber(d)
end

local function age_at(birth, release)
	local by, bm, bd = date_parts(birth)
	local ry, rm, rd = date_parts(release)
	if not by or not ry then return nil end
	local age = ry - by
	local exact = bm and rm and bd and rd
	if exact and (rm < bm or (rm == bm and rd < bd)) then age = age - 1 end
	if age <= 0 or age >= 100 then return nil end
	return age, not exact
end

-- Age today (nil when unknown)
function V.age_now(birth)
	local age = age_at(birth, os.date('%Y-%m-%d'))
	return age
end

-- Returns list of {name, photo, age, approx}
function V.lookup(path)
	local dir = settings_dir()
	if not dir or not path then return {} end
	local index = load_hub(dir)
	if not index then return {} end
	local code, from_title = V.current_code(path)
	local img
	if from_title then
		-- the file name says another film: its VHA tags (by path) would be that film's cast
		img = index.by_code[padded(code)]
	else
		img = index.by_path[norm_path(path)] or (code and index.by_code[padded(code)])
	end
	if not img then return {} end
	local persons, nodes = person_set(dir)
	local people = read_json(join_path(dir, join_path('wsq-online', 'people.json'))) or {}
	local r18 = read_json(join_path(dir, join_path('wsq-online', 'r18-cache.json'))) or {}
	code = code or V.code_of(img.fileName)
	local meta = code and (r18[code] or r18[padded(code)])
	local release = meta and not meta.none and meta.release or ''
	local cast = {}
	local seen = {}
	for _, tag in ipairs(effective_tags(img, index.folder_tags, nodes)) do
		local person = people[tag]
		if persons[tag] or (person and next(persons) == nil) then
			local manual = person and person.manual or {}
			local profile = person and person.profile or {}
			local birth = manual.birth or profile.birth
			local photo = manual.photo or (person and person.photo)
			local rel = release
			if rel == '' and person and code then
				for _, film in ipairs(person.filmography or {}) do
					if film.code and padded(V.code_of(film.code) or film.code) == padded(code) and film.date then
						rel = film.date
						break
					end
				end
			end
			if rel == '' and img.year then rel = tostring(img.year) end
			local age, approx = age_at(birth, rel)
			if photo and photo ~= '' then
				local info = utils.file_info(photo)
				if not info or not info.is_file then photo = nil end
			else
				photo = nil
			end
			-- one person tagged twice (alias, other romanization such as Goto/Gotou, same R18 id, kanji or photo):
			-- show her once
			local keys = person_keys(tag, nodes[tag], person, photo)
			local own = photo ~= nil and manual.photo ~= nil and manual.photo ~= ''
			local entry
			for _, k in ipairs(keys) do if seen[k] then entry = seen[k] break end end
			if entry then
				-- the same person again: keep one portrait, but take the better data of the two
				-- (the user's own photo first, then any photo; a birth date when the first had none)
				if photo and (not entry.photo or (own and not entry.own)) then
					entry.photo, entry.own = photo, own
				end
				if not entry.birth and birth then
					entry.birth, entry.age, entry.approx, entry.release = birth, age, approx, rel
				end
			else
				entry = {name = tag, photo = photo, own = own, age = age, approx = approx, birth = birth, release = rel}
				cast[#cast + 1] = entry
			end
			for _, k in ipairs(keys) do seen[k] = entry end
		end
	end
	return cast
end

--[[ Online fallback: R18.dev (cast, photo, release date) + javdatabase.com (date of birth, the same
source VHA WsQ uses), cached in options.cast_cache:
  <CODE>.json          {code, release, cast = [{name, id, photo, birth}]} or {none = true, at}
  photos/<id>.jpg      actress photo (a few KB)
  people/<id>.json     {birth, at}
]]

local function cache_path(...) return join_path(mp.command_native({'expand-path', options.cast_cache}), table.concat({...}, '/')) end

local function mkdirs(dir)
	if state.platform == 'windows' then
		mp.command_native({name = 'subprocess', args = {'cmd', '/d', '/c', 'mkdir', dir:gsub('/', '\\')},
			playback_only = false, capture_stdout = true, capture_stderr = true})
	else
		mp.command_native({name = 'subprocess', args = {'mkdir', '-p', dir}, playback_only = false,
			capture_stdout = true, capture_stderr = true})
	end
end

local function write_json(path, data)
	local f = io.open(path, 'wb')
	if not f then return end
	f:write(utils.format_json(data))
	f:close()
end

local function file_exists(path)
	local info = path and utils.file_info(path)
	return info and info.is_file
end

---@param out string|nil save the body to this file instead of returning it
local function curl(url, callback, out)
	local args = {'curl', '-sL', '--max-time', '20', '-A', 'mpv-WsQ (personal player)', url}
	if out then itable_append(args, {'-o', out}) end
	mp.command_native_async({
		name = 'subprocess', args = args, playback_only = false, capture_stdout = true, capture_stderr = true,
	}, function(success, result)
		local ok = success and result and result.status == 0
		if not ok then msg.warn('cast: curl failed for ' .. url) end
		callback(ok and (out and true or result.stdout) or nil)
	end)
end

local function cast_from_cache(entry)
	local cast = {}
	local seen = {}
	for _, person in ipairs(entry.cast or {}) do
		local key = person.id and ('id:' .. tostring(person.id)) or ('n:' .. (name_key(person.name) or ''))
		if not seen[key] then
			seen[key] = true
			local age, approx = age_at(person.birth, entry.release)
			cast[#cast + 1] = {
				name = person.name, photo = file_exists(person.photo) and person.photo or nil,
				age = age, approx = approx, birth = person.birth, release = entry.release, online = true,
			}
		end
	end
	return cast
end

local function slugs_for(name)
	local words = {}
	for w in name:lower():gmatch('[%w]+') do words[#words + 1] = w end
	local list = {table.concat(words, '-')}
	if #words == 2 then list[2] = words[2] .. '-' .. words[1] end
	return list
end

-- Date of birth from javdatabase.com/idols/<slug>/ (both name orders), cached per actress id
local function fetch_birth(person, done)
	local people_file = cache_path('people', tostring(person.id) .. '.json')
	local cached = read_json(people_file)
	if cached then return done(cached.birth or '') end
	local slugs, i = slugs_for(person.name), 0
	local function next_slug()
		i = i + 1
		if not slugs[i] then
			write_json(people_file, {birth = '', at = os.time()})
			return done('')
		end
		curl('https://www.javdatabase.com/idols/' .. slugs[i] .. '/', function(html)
			local birth = html and html:match('DOB:%s*</?[^>]*>?%s*(%d%d%d%d%-%d%d%-%d%d)')
				or (html and html:gsub('<[^>]+>', ' '):match('DOB:%s*(%d%d%d%d%-%d%d%-%d%d)'))
			-- When R18 knows the Japanese name, the profile must show it too (avoids a namesake).
			if birth and person.kanji and person.kanji:match('[\128-\255]') and not html:find(person.kanji, 1, true) then
				birth = nil
			end
			if birth then
				write_json(people_file, {birth = birth, at = os.time()})
				done(birth)
			else
				next_slug()
			end
		end)
	end
	next_slug()
end

local fetching = {}

function V.fetch_online(code, path, force)
	local code_file = cache_path(code .. '.json')
	local cached = not force and read_json(code_file)
	if cached then
		if cached.none and os.time() - (cached.at or 0) > 7 * 86400 then
			cached = nil -- unknown codes get another try after a week
		elseif not cached.none then
			V.cast = cast_from_cache(cached)
			request_render()
			return
		else
			return
		end
	end
	if fetching[code] then return end
	fetching[code] = true
	mkdirs(cache_path('photos'))
	mkdirs(cache_path('people'))
	local function finish(entry)
		fetching[code] = nil
		write_json(code_file, entry)
		if V.cast_path == path and not entry.none then
			V.cast = cast_from_cache(entry)
			request_render()
		end
	end
	curl('https://r18.dev/videos/vod/movies/detail/-/dvd_id=' .. code:lower() .. '/json', function(body)
		local a = body and utils.parse_json(body)
		if not a or not a.content_id then
			if body then finish({code = code, none = true, at = os.time()}) else fetching[code] = nil end
			return
		end
		curl('https://r18.dev/videos/vod/movies/detail/-/combined=' .. a.content_id .. '/json', function(body2)
			local d = body2 and utils.parse_json(body2)
			if not d then
				fetching[code] = nil
				return
			end
			local entry = {code = code, release = (d.release_date or a.release_date or ''):sub(1, 10), cast = {}}
			local list = d.actresses or {}
			local i = 0
			local function next_person()
				i = i + 1
				local x = list[i]
				if not x then return finish(entry) end
				local person = {
					name = x.name_romaji ~= '' and x.name_romaji or x.name_kanji or '?', id = x.id,
					kanji = x.name_kanji,
				}
				entry.cast[#entry.cast + 1] = person
				local function after_photo()
					fetch_birth(person, function(birth)
						person.birth = birth
						person.kanji = nil
						next_person()
					end)
				end
				local photo = x.image_url and x.image_url ~= '' and cache_path('photos', tostring(x.id) .. '.jpg')
				if photo and file_exists(photo) then
					person.photo = photo
					after_photo()
				elseif photo then
					curl('https://pics.dmm.co.jp/mono/actjpgs/' .. x.image_url, function(ok)
						if ok and file_exists(photo) then person.photo = photo end
						after_photo()
					end, photo)
				else
					after_photo()
				end
			end
			next_person()
		end)
	end)
end

function V.open_menu()
	local items = {}
	for _, person in ipairs(V.cast) do
		local hint = {}
		if person.age then hint[#hint + 1] = (person.approx and '~' or '') .. person.age .. ' l.' end
		if person.birth and person.birth ~= '' then hint[#hint + 1] = 'ur. ' .. person.birth end
		items[#items + 1] = {title = person.name, hint = table.concat(hint, ' · '), value = 'ignore'}
	end
	local code, from_title, file_code = nil, false, nil
	if V.cast_path then code, from_title, file_code = V.current_code(V.cast_path) end
	if code and from_title and file_code then
		if #items > 0 then items[#items].separator = true end
		items[#items + 1] = {
			title = 'Kod z tytułu MKV: ' .. code, hint = 'nazwa pliku: ' .. file_code, value = 'ignore', muted = true,
		}
	end
	if code then
		if #items > 0 then items[#items].separator = true end
		items[#items + 1] = {
			title = 'Pobierz ponownie z R18 (' .. code .. ')', value = {'script-message-to', 'uosc', 'wsq-cast-refresh'},
		}
	end
	local release = V.cast[1] and V.cast[1].release
	open_command_menu({
		type = 'wsq_cast', title = 'Obsada' .. (release and release ~= '' and (' · premiera ' .. release) or ''),
		items = items,
	})
end

function V.update()
	local path = mp.get_property_native('path')
	V.cast, V.cast_path = {}, nil
	if path and not is_protocol(path) and options.vha_cast then
		path = mp.command_native({'normalize-path', path})
		local ok, result = pcall(V.lookup, path)
		if ok then
			V.cast = result
		else
			msg.warn('VHA: ' .. tostring(result))
		end
		V.cast_path = path
		-- Not in VHA (or no actress tags there): R18.dev, cached
		if #V.cast == 0 and options.cast_online then
			local code = V.current_code(path)
			if code then V.fetch_online(code, path) end
		end
	end
	request_render()
end

mp.register_event('file-loaded', function() V.update() end)
mp.register_event('end-file', function()
	V.cast = {}
	wsq_overlay(options.cast_overlay_id, '')
end)
mp.register_script_message('wsq-cast-refresh', function()
	local path = V.cast_path
	local code = path and V.current_code(path)
	if code then V.fetch_online(code, path, true) end
end)
mp.add_key_binding(nil, 'wsq-cast', function() V.open_menu() end)
