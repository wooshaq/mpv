lua_files = ['defaults.lua', 'assdraw.lua', 'options.lua', 'osc.lua',
             'ytdl_hook.lua', 'stats.lua', 'console.lua', 'auto_profiles.lua',
             'input.lua', 'fzy.lua', 'select.lua', 'positioning.lua',
             'commands.lua', 'context_menu.lua']
foreach file: lua_files
    lua_file = custom_target(file,
        input: file,
        output: file + '.inc',
        command: [file2string, '@INPUT@', '@OUTPUT@', '@SOURCE_ROOT@'],
    )
    sources += lua_file
endforeach

# WsQ: uosc built in as the main OSC
uosc_lua_files = [
    'elements/BufferingIndicator.lua',
    'elements/Button.lua',
    'elements/Controls.lua',
    'elements/Curtain.lua',
    'elements/CycleButton.lua',
    'elements/Element.lua',
    'elements/Elements.lua',
    'elements/ManagedButton.lua',
    'elements/Menu.lua',
    'elements/PauseIndicator.lua',
    'elements/Speed.lua',
    'elements/Timeline.lua',
    'elements/TopBar.lua',
    'elements/Updater.lua',
    'elements/Volume.lua',
    'elements/WindowBorder.lua',
    'elements/WsqScenes.lua',
    'elements/WsqTagPicker.lua',
    'lib/ass.lua',
    'lib/buttons.lua',
    'lib/char_conv.lua',
    'lib/cursor.lua',
    'lib/intl.lua',
    'lib/menus.lua',
    'lib/std.lua',
    'lib/tags.lua',
    'lib/text.lua',
    'lib/utils.lua',
    'lib/vha.lua',
    'main.lua',
]
foreach file: uosc_lua_files
    uosc_lua_file = custom_target('uosc_' + file.underscorify(),
        input: join_paths('uosc', file),
        output: 'uosc_' + file.underscorify() + '.inc',
        command: [file2string, '@INPUT@', '@OUTPUT@', '@SOURCE_ROOT@'],
    )
    sources += uosc_lua_file
endforeach
