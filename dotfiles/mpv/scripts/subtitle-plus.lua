
local options = {
    user_slang = { "en", "es", "ja" }
}

local video_tracks = {}
local audio_tracks = {}
local filtered_sub_count = 0
local filtered_sub_tracks = {}

local function format_track_osd(track, selected_id)
    local attributes = { "visual-impaired", "hearing-impaired", "forced", "default", "original" }
    local track_info = ""

    if track.type == "video" then
        track_info = string.format(" %sx%s %.3f fps", track["demux-w"], track["demux-h"], track["demux-fps"] or 0)
    elseif track.type == "audio" then
        track_info = string.format(" %sch %s Hz", track["demux-channel-count"], track["demux-samplerate"])
    end

    local special = {}
    for _, attr in ipairs(attributes) do
        if track[attr] then
            table.insert(special, attr)
        end
    end

    local track_attributes = table.concat(special, " ")
    return string.format(
        "%s: %s (%d)%s (%s%s%s%s)%s",
        track.type:gsub("^%l", string.upper),
        track.id == selected_id and "●" or "○",
        track.id,
        track.title and (" '" .. track.title .. "'") or "",
        track.lang and (track.lang .. " ") or "",
        track.codec,
        track["codec-profile"] and (" [" .. track["codec-profile"] .. "]") or "",
        track_info,
        track_attributes ~= "" and (" [" .. track_attributes .. "]") or ""
    )
end

local function get_filtered_tracks_osd()
    local output = {}

    local selected_video_id = mp.get_property_number("vid")
    for _, track in ipairs(video_tracks) do
        table.insert(output, format_track_osd(track, selected_video_id))
    end
    table.insert(output, "")

    local selected_audio_id = mp.get_property_number("aid")
    for _, track in ipairs(audio_tracks) do
        table.insert(output, format_track_osd(track, selected_audio_id))
    end
    table.insert(output, "")

    local selected_sub_id = mp.get_property_number("sid")
    for _, track in ipairs(filtered_sub_tracks) do
        table.insert(output, format_track_osd(track, selected_sub_id))
    end

    return table.concat(output, "\n")
end

local function show_filtered_track_list()
    print("show_filtered_track_list")

    mp.osd_message(get_filtered_tracks_osd(), 3)
    -- print(track_list)
    -- print(#track_list)
    -- mp.osd_message(track_list, 3)


    -- print(table.concat(filtered_sub_tracks, "\n"))
    -- mp.osd_message(table.concat(filtered_sub_tracks, "\n"), 3)
    -- for _, sub in ipairs(filtered_sub_tracks) do
    --     mp.osd_message(sub, 3)
    -- end
end

local function get_track_properties(track)
    local new_track = {
        id = track.id,
        type = track.type,
        lang = track.lang,
        title = track.title or nil,
        default = track.default,
        forced = track.forced,
        external = track.external or false,
        original = track.original or false,
        codec = track.codec,
        ["codec-profile"] = track["codec-profile"],
        ["visual-impaired"] = track["visual-impaired"] or false,
        ["hearing-impaired"] = track["hearing-impaired"] or false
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
    for _, track in ipairs(tracks) do
        if track.type == "sub" then
            for _, slang in ipairs(options.user_slang) do
                if string.sub(track.lang, 1, #slang) == slang then
                    filtered_sub_count = filtered_sub_count + 1
                    table.insert(filtered_sub_tracks, get_track_properties(track))
                    break
                end
            end
        elseif track.type == "video" then
            table.insert(video_tracks, get_track_properties(track))
        elseif track.type == "audio" then
            table.insert(audio_tracks, get_track_properties(track))
        end
    end
end

mp.register_event("file-loaded", function()
    print("main function")
    filter_tracks()
end)

-- mp.add_key_binding('Shift+F9', 'show-filtered-track-list', function() mp.commandv("show-text", ${filtered_sub_tracks}, 5000) end)
mp.add_key_binding('Shift+F9', 'show-filtered-track-list', show_filtered_track_list, { repeatable = true })
