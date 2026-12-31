global function spotilyricsSettings_Init

void function spotilyricsSettings_Init(){
    ModSettings_AddModTitle(    "^1DD35E00SpotiLyrics" )

    ModSettings_AddModCategory( "^FFFFFF00> Spotify" )
    AddConVarSetting( "SPOTIRUI_UPDATE_RATE",              "Seconds between Spotify checks",   "float" )
    AddConVarSetting( "SPOTIRUI_MAX_SONG_TITLE_LENGTH",    "Max song title characters",        "int" )
    AddConVarSetting( "SPOTIRUI_MAX_ARTIST_LENGTH",        "Max artist list characters",       "int" )

    ModSettings_AddModCategory( "^FFFFFF00> Lyrics" )
    AddConVarSetting( "cv_spotilyrics_offset",             "Lyrics offset (seconds, + is earlier)", "float" )
    AddConVarSetting( "cv_lrcchain_positionX",             "x position",                       "float" )
    AddConVarSetting( "cv_lrcchain_positionY",             "y position",                       "float" )
    AddConVarSetting( "cv_lrcchain_lyricsColor",           "Lyric color (R G B)",              "string" )
    AddConVarSetting( "cv_lrcchain_instrumentalColor",     "Instrumental color (R G B)",       "string" )
    AddConVarSetting( "cv_lrcchain_instrumentalFiller",    "Instrumental filler",              "string" )
    AddConVarSetting( "cv_lrcchain_lyricsFontSize",        "Lyrics font size",                 "float" )
    AddConVarSetting( "cv_lrcchain_instrumentalFontSize",  "Instrumental font size",           "float" )
    AddConVarSetting( "cv_lrcchain_lineSyncBuffer",        "Line sync buffer",                 "float" )
}
