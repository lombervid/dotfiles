local msg = require("mp.msg")
local options = require("mp.options")

-- ============================
-- custom string functions
-- ============================

---@param s string
---@return string
function string.trim(s)
    return (s:gsub("^%s*(.-)%s*$", "%1"))
end

---@param s string
---@param sep string
---@return table
function string.split(s, sep)
    local fields = {}
    local pattern = string.format("[^%s]+", sep)
    for i in string.gmatch(s, pattern) do
        local value = i:trim()
        if value ~= "" then
            table.insert(fields, value)
        end
    end
    return fields
end

-- ============================
-- enf custom string functions
-- ============================

-- default user options
local user_opts = {
    slang_filter = mp.get_property("slang"),
    include_forced_subtitles = false,
    use_real_track_identifiers = false,
    add_toggle_key_binding = true,
    toggle_key_binding = "Ctrl+j",
    add_full_track_list_key_binding = true,
    full_track_list_key_binding = "Shift+F9",
}

-- variable declarations
local video_tracks = {}
local audio_tracks = {}
local active_subtitle_index = 0
local total_filtered_subtitles = 0
local subtitle_tracks = {}
local are_keybindings_active = false
-- user key bindings preference
local are_user_keybindings_active = true

-- read user options
options.read_options(user_opts, "subtitle-plus")

-- convert comma-separated string to table
user_opts.slang_filter = user_opts.slang_filter:split(",")

-- ============================
-- OSD track list
-- ============================

local function format_track_osd(track)
    local special_attributes = { "default", "visual-impaired", "hearing-impaired", "forced", "original", "external" }

    local track_info = ""
    if track.type == "video" and not track.image then
        track_info = string.format(" %sx%s %.3f fps", track["demux-w"], track["demux-h"], track["demux-fps"] or 0)
    elseif track.type == "audio" then
        track_info = string.format(" %sch %s Hz", track["demux-channel-count"], track["demux-samplerate"])
    end

    local special_attributes_text = {}
    for _, attr in ipairs(special_attributes) do
        if track[attr] then
            table.insert(special_attributes_text, attr)
        end
    end

    local track_attributes = table.concat(special_attributes_text, " ")
    return string.format(
        "(%d)%s (%s%s%s%s)%s",
        track.order,
        track.title and (" '"..track.title.."'") or "",
        track.lang and (track.lang.." ") or "",
        track.codec,
        track["codec-profile"] and (" ["..track["codec-profile"].."]") or "",
        track_info,
        (track_attributes ~= "") and (" ["..track_attributes.."]") or ""
    )
end

local function format_track_list_item_osd(track, selected_id)
    return string.format(
        "%s: %s %s",
        track.image and "Image" or track.type:gsub("^%l", string.upper),
        (track.id == selected_id) and "●" or "○",
        format_track_osd(track)
    )
end

local function format_track_list_osd(track_list, selected_id)
    local osd_output = {}
    for _, track in ipairs(track_list) do
        table.insert(osd_output, format_track_list_item_osd(track, selected_id))
    end
    return table.concat(osd_output, "\n")
end

local function show_filtered_track_lists()
    local osd_output = ""

    osd_output = osd_output..format_track_list_osd(video_tracks, mp.get_property_number("current-tracks/video/id")).."\n\n"
    osd_output = osd_output..format_track_list_osd(audio_tracks, mp.get_property_number("current-tracks/audio/id")).."\n\n"
    osd_output = osd_output..format_track_list_osd(subtitle_tracks, mp.get_property_number("current-tracks/sub/id"))

    mp.osd_message(osd_output, 2)
end

-- ============================
-- End OSD track list
-- ============================

local function get_track_properties(track, index)
    local order = user_opts.use_real_track_identifiers and track.id or index
    local new_track = {
        id = track.id,
        order = order or track.id,
        type = track.type,
        lang = track.lang,
        title = track.title or nil,
        image = track.image,
        albumart = track.albumart,
        default = track.default,
        forced = track.forced,
        external = track.external or false,
        original = track.original or false,
        commentary = track.commentary or false,
        codec = track.codec,
        ["codec-profile"] = track["codec-profile"],
        ["visual-impaired"] = track["visual-impaired"] or false,
        ["hearing-impaired"] = track["hearing-impaired"] or false,
    }

    if track.type == "video" then
        new_track["demux-w"] = track["demux-w"]
        new_track["demux-h"] = track["demux-h"]
        new_track["demux-fps"] = track["demux-fps"]
    elseif track.type == "audio" then
        new_track["demux-channel-count"] = track["demux-channel-count"]
        new_track["demux-samplerate"] = track["demux-samplerate"]
    end

    return new_track
end

local function filter_tracks()
    local tracks = mp.get_property_native("track-list")
    local s_index, a_index, v_index = 1, 1, 1
    for _, track in ipairs(tracks) do
        if track.type == "sub" then
            if not track.forced or user_opts.include_forced_subtitles then
                for _, slang in ipairs(user_opts.slang_filter) do
                    if string.sub(track.lang, 1, #slang) == slang then
                        total_filtered_subtitles = total_filtered_subtitles + 1
                        table.insert(subtitle_tracks, get_track_properties(track, s_index))
                        s_index = s_index + 1
                        break
                    end
                end
            end
        elseif track.type == "video" then
            table.insert(video_tracks, get_track_properties(track, v_index))
            v_index = v_index + 1
        elseif track.type == "audio" then
            table.insert(audio_tracks, get_track_properties(track, a_index))
            a_index = a_index + 1
        end
    end
end

local function get_active_subtitle_index()
    local sid = mp.get_property_number("current-tracks/sub/id")
    local active = 0.5
    for index, track in ipairs(subtitle_tracks) do
        if track.id == sid then
            return index
        elseif track.id > sid then
            return active
        end
        active = index + 0.5
    end
    return active
end

local function update_sid()
    local new_sid = (active_subtitle_index > 0) and subtitle_tracks[active_subtitle_index].id or 0
    mp.set_property("sid", new_sid)
    if new_sid ~= 0 then
        mp.osd_message("Subtitles: "..format_track_osd(subtitle_tracks[active_subtitle_index]), 2)
    else
        mp.osd_message("Subtitles: no", 2)
    end
end

local function cycle_subtitle()
    -- if it is a fractional number, round it up, otherwise add 1
    active_subtitle_index = (active_subtitle_index % 1 == 0) and (active_subtitle_index + 1) or math.ceil(active_subtitle_index)
    if active_subtitle_index > total_filtered_subtitles then
        active_subtitle_index = 0
    end
    update_sid()
end

local function cycle_subtitle_down()
    -- if it is a fractional number, round it down, otherwise subtract 1
    active_subtitle_index = (active_subtitle_index % 1 == 0) and (active_subtitle_index - 1) or math.floor(active_subtitle_index)
    if active_subtitle_index < 0 then
        active_subtitle_index = total_filtered_subtitles
    end
    update_sid()
end

local function add_keybindings()
    if are_keybindings_active then
        return
    end

    are_keybindings_active = true
    mp.add_key_binding("F9", "show-filtered-track-list", show_filtered_track_lists, { repeatable = true })
    mp.add_key_binding("j", "cycle-filtered-sub", cycle_subtitle)
    mp.add_key_binding("J", "cycle-filtered-sub-down", cycle_subtitle_down)
    mp.osd_message("Enable subtitle plus keybindings", 2)
    if user_opts.add_full_track_list_key_binding then
        mp.add_key_binding(
            user_opts.full_track_list_key_binding,
            "show-track-list",
            function() mp.osd_message(mp.get_property_osd("track-list"), 2) end,
            { repeatable = true }
        )
    end
    active_subtitle_index = get_active_subtitle_index()
end

local function remove_keybindings()
    if not are_keybindings_active then
        return
    end

    are_keybindings_active = false
    mp.remove_key_binding("show-filtered-track-list")
    mp.remove_key_binding("cycle-filtered-sub")
    mp.remove_key_binding("cycle-filtered-sub-down")
    mp.remove_key_binding("show-track-list")
    mp.osd_message("Disable subtitle plus keybindings", 2)
end

local function toggle_keybindings()
    if are_keybindings_active then
        are_user_keybindings_active = false
        remove_keybindings()
    else
        are_user_keybindings_active = true
        add_keybindings()
    end
end

local function subtitle_plus()
    mp.unregister_event(subtitle_plus)

    if #user_opts.slang_filter == 0 then
        msg.info("no languages to filter")
        return
    end

    filter_tracks()
    if total_filtered_subtitles == 0 then
        msg.info("no filtered subtitles tracks")
        return
    end

    if are_user_keybindings_active then
        add_keybindings()
    end
end

local function new_file_reset()
    msg.info("new file, resetting variables")
    video_tracks = {}
    audio_tracks = {}
    subtitle_tracks = {}
    active_subtitle_index = 0
    total_filtered_subtitles = 0
    are_keybindings_active = false
    remove_keybindings()
    mp.register_event("playback-restart", subtitle_plus)
end

mp.register_event("start-file", new_file_reset)

if user_opts.add_toggle_key_binding then
    mp.add_key_binding(user_opts.toggle_key_binding, "toggle-filtered-sub-keybindings", toggle_keybindings)
end
