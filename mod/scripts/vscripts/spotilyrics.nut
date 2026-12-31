untyped

// SpotiLyrics
// Spotify HUD based on SpotiRUI by @drachenfruchl
// Lyrics display based on lrcchain by @salazzie
// Needs drachenfruchl's "tools" mod, v1.0.2 or newer (CChain + dtool_ functions)

global function spotilyrics_Init

const string SL_CREDENTIALS = "credentials.json"
const string SL_USER_AGENT = "SpotiLyrics/1.0.0 (Titanfall 2 Northstar mod)"
const int SL_LOGIN_LIFETIME = 15552000 // Spotify logins last 180 days
const int SL_NOTHING_SHOWN = -100

struct SLLine{
    float start
    string text
}

struct{
    string clientID
    string clientSecret
    string accessToken
    string refreshToken
    int authorizedAt = 0
}slApi

// what Spotify said it was playing the last time we asked
struct{
    bool active = false
    string key = ""
    string title
    string artists
    int volume = -1
    string repeatState
    bool shuffle
    bool smartShuffle
    bool isPlaying
    float position  // seconds into the song at sampledAt
    float duration
    float sampledAt
}slNow

struct{
    CharChain& chain
    table< string, string > status
    table< string, array< SLLine > > lines
    string shownKey = ""
    int shownIndex = -100
    float clearAt = 0.0
}slLyrics

struct{
    vector origin = < 0.0, 0.4, 0.0 >
    var title = null
    var artists = null
    var status = null
    var bar = null
    var credit = null
    bool exists = false
    string titleKey = ""
    float titleShownAt = 0.0
}slHud

// replacements for U+00C0 .. U+00FF
array< string > SL_LATIN1 = [
    "A", "A", "A", "A", "Ae", "A", "AE", "C",   "E", "E", "E", "E", "I", "I", "I", "I",
    "D", "N", "O", "O", "O", "O", "Oe", "x",    "O", "U", "U", "U", "Ue", "Y", "Th", "ss",
    "a", "a", "a", "a", "ae", "a", "ae", "c",   "e", "e", "e", "e", "i", "i", "i", "i",
    "d", "n", "o", "o", "o", "o", "oe", "/",    "o", "u", "u", "u", "ue", "y", "th", "y"
]

// replacements for U+0100 .. U+017F, one letter each
const string SL_LATIN_A = "AaAaAaCcCcCcCcDdDdEeEeEeEeEeGgGgGgGgHhHhIiIiIiIiIiIiJjKkkLlLlLlLlLlNnNnNnnNnOoOoOoOoRrRrRrSsSsSsSsTtTtTtUuUuUuUuUuUuWwYyYZzZzZzs"

////////////////////////////////////////////////////////////////////////////////////////////////////
// STARTUP
////////////////////////////////////////////////////////////////////////////////////////////////////

void function spotilyrics_Init(){
    dtool_waitForValidGamestate( 4, spotilyrics_Start )
}

void function spotilyrics_Start(){
    if( !loadCredentials() ){
        slNotify( "No Spotify login found. Run RUNME.bat in the SpotiLyrics mod folder" )
        return
    }

    warnIfLoginExpiresSoon()

    slLyrics.chain = CChain_Create( < 0.5, 1.02, 0.0 > )

    thread pollSpotify()
    thread runHud()
    slNotify( "Ready" )
}

void function debugPrint( string text ){
    printt( "[SpotiLyrics] " + text )
}

void function slNotify( string text ){
    debugPrint( text )
    Obituary_Print_Localized( "`0" + text + " `1[SPOTILYRICS]", <29, 212, 94>, <255, 255, 255>, <255, 255, 255>, <0, 0, 0>, 1.0 )
}

////////////////////////////////////////////////////////////////////////////////////////////////////
// WEB REQUESTS
////////////////////////////////////////////////////////////////////////////////////////////////////

// Sends a request and waits for the answer. status stays 0 if it never got through
table function slSendRequest( HttpRequest request ){
    table result = {
        done = false,
        status = 0,
        body = "",
        retryAfter = 0,
        arrivedAt = 0.0
    }

    void functionref( HttpRequestResponse ) onSuccess = void function( HttpRequestResponse response ) : ( result ){
        result.status = response.statusCode
        result.body = response.body
        foreach( string name, array< string > values in response.headers ){
            if( name.tolower() == "retry-after" && values.len() > 0 )
                result.retryAfter = values[0].tointeger()
        }
        result.arrivedAt = Time()
        result.done = true
    }

    void functionref( HttpRequestFailure ) onFailure = void function( HttpRequestFailure failure ) : ( result ){
        debugPrint( format( "Request failed [%i]: %s", failure.errorCode, failure.errorMessage ) )
        result.done = true
    }

    request.timeout = 10

    if( !NSHttpRequest( request, onSuccess, onFailure ) )
        result.done = true

    while( !result.done )
        wait 0

    return result
}

table function slDecodeObject( string body ){
    string trimmed = strip( body )
    if( trimmed.len() == 0 || trimmed.slice( 0, 1 ) != "{" )
        return {}
    return DecodeJSON( trimmed )
}

////////////////////////////////////////////////////////////////////////////////////////////////////
// SPOTIFY LOGIN
////////////////////////////////////////////////////////////////////////////////////////////////////

bool function loadCredentials(){
    if( !NSDoesFileExist( SL_CREDENTIALS ) )
        return false

    table state = { done = false, content = "" }

    void functionref( string ) onLoad = void function( string content ) : ( state ){
        state.content = content
        state.done = true
    }
    void functionref() onFail = void function() : ( state ){
        state.done = true
    }

    NSLoadFile( SL_CREDENTIALS, onLoad, onFail )

    while( !state.done )
        wait 0

    table json = slDecodeObject( expect string( state.content ) )

    if( !( "SPOTIRUI_CLIENT_ID" in json ) || !( "SPOTIRUI_CLIENT_SECRET" in json ) || !( "SPOTIRUI_REFRESH_TOKEN" in json ) )
        return false

    slApi.clientID     = expect string( json[ "SPOTIRUI_CLIENT_ID" ] )
    slApi.clientSecret = expect string( json[ "SPOTIRUI_CLIENT_SECRET" ] )
    slApi.refreshToken = expect string( json[ "SPOTIRUI_REFRESH_TOKEN" ] )

    if( "SPOTIRUI_ACCESS_TOKEN" in json )
        slApi.accessToken = expect string( json[ "SPOTIRUI_ACCESS_TOKEN" ] )
    if( "AUTHORIZED_AT" in json )
        slApi.authorizedAt = expect int( json[ "AUTHORIZED_AT" ] )

    return true
}

void function saveCredentials(){
    table json = {}
    json[ "SPOTIRUI_CLIENT_ID" ]     <- slApi.clientID
    json[ "SPOTIRUI_CLIENT_SECRET" ] <- slApi.clientSecret
    json[ "SPOTIRUI_ACCESS_TOKEN" ]  <- slApi.accessToken
    json[ "SPOTIRUI_REFRESH_TOKEN" ] <- slApi.refreshToken
    json[ "AUTHORIZED_AT" ]          <- slApi.authorizedAt
    NSSaveJSONFile( SL_CREDENTIALS, json )
}

void function warnIfLoginExpiresSoon(){
    if( slApi.authorizedAt <= 0 )
        return

    int daysLeft = ( slApi.authorizedAt + SL_LOGIN_LIFETIME - GetUnixTimestamp() ) / 86400
    if( daysLeft >= 0 && daysLeft <= 14 )
        slNotify( format( "Spotify login expires in %i days. Run RUNME.bat again", daysLeft ) )
}

// returns "ok", "expired" or "failed"
string function refreshAccessToken(){
    HttpRequest request
    request.method = HttpRequestMethod.POST
    request.url = "https://accounts.spotify.com/api/token"
    request.contentType = "application/x-www-form-urlencoded"
    request.body = "grant_type=refresh_token&refresh_token=" + slApi.refreshToken
    request.headers[ "Authorization" ] <- [ "Basic " + dtool_base64encode( slApi.clientID + ":" + slApi.clientSecret ) ]

    table result = slSendRequest( request )
    table json = slDecodeObject( expect string( result.body ) )

    if( result.status == 200 && "access_token" in json ){
        slApi.accessToken = "Bearer " + expect string( json[ "access_token" ] )
        if( "refresh_token" in json )
            slApi.refreshToken = expect string( json[ "refresh_token" ] )
        saveCredentials()
        return "ok"
    }

    if( "error" in json && json[ "error" ] == "invalid_grant" )
        return "expired"

    debugPrint( format( "Could not refresh the access token (status %i)", expect int( result.status ) ) )
    return "failed"
}

////////////////////////////////////////////////////////////////////////////////////////////////////
// SPOTIFY PLAYBACK
////////////////////////////////////////////////////////////////////////////////////////////////////

float function slPosition(){
    float position = slNow.position
    if( slNow.isPlaying )
        position += Time() - slNow.sampledAt
    return min( position, slNow.duration )
}

void function pollSpotify(){
    bool refreshedLast = false
    bool saidIdle = false
    bool saidForbidden = false
    int failures = 0

    for(;;){
        HttpRequest request
        request.method = HttpRequestMethod.GET
        request.url = "https://api.spotify.com/v1/me/player"
        request.headers[ "Authorization" ] <- [ slApi.accessToken ]

        float sentAt = Time()
        table result = slSendRequest( request )
        int status = expect int( result.status )
        float pause = max( GetConVarFloat( "SPOTIRUI_UPDATE_RATE" ), 1.0 )

        if( status == 401 ){
            if( refreshedLast )
                wait 60 // a brand new token was refused, don't hammer Spotify

            string outcome = refreshAccessToken()
            refreshedLast = true

            if( outcome == "expired" ){
                slNow.active = false
                slNotify( "Spotify login expired. Run RUNME.bat again, then change map" )
                return
            }
            if( outcome == "failed" )
                wait 15
            continue
        }
        refreshedLast = false

        if( status == 429 ){
            int seconds = expect int( result.retryAfter )
            if( seconds < 5 )
                seconds = 5
            if( seconds > 30 ){
                slNow.active = false
                slNotify( format( "Spotify rate limit, waiting %i seconds", seconds ) )
            }
            wait seconds
            continue
        }

        if( status == 403 ){
            slNow.active = false
            if( !saidForbidden )
                slNotify( "Spotify refused (403). Check that the app owner has Premium" )
            saidForbidden = true
            wait 60
            continue
        }

        if( status != 200 && status != 204 ){
            failures++
            if( failures >= 3 )
                slNow.active = false
            wait 5
            continue
        }
        failures = 0

        bool playing = false
        if( status == 200 ){
            try{
                playing = updatePlayback( slDecodeObject( expect string( result.body ) ), sentAt, expect float( result.arrivedAt ) )
            }catch( e ){
                debugPrint( "Could not read Spotify's answer: " + e )
            }
        }

        if( !playing ){
            slNow.active = false
            if( !saidIdle )
                slNotify( "Play a song on Spotify to show it here" )
            saidIdle = true
            wait 5
            continue
        }
        saidIdle = false

        // ask again right as the song ends so the next one shows up quickly
        if( slNow.isPlaying ){
            float remaining = slNow.duration - slPosition()
            if( remaining + 0.3 < pause )
                pause = max( remaining + 0.3, 0.5 )
        }

        wait pause
    }
}

// false means there is no song to show (nothing playing, an advert or a podcast)
bool function updatePlayback( table data, float sentAt, float arrivedAt ){
    if( !( "item" in data ) )
        return false

    table item = expect table( data[ "item" ] )
    if( !( "name" in item ) || !( "duration_ms" in item ) || !( "artists" in item ) )
        return false

    string rawTitle = expect string( item[ "name" ] )
    int durationMS = expect int( item[ "duration_ms" ] )
    string key = "id" in item ? expect string( item[ "id" ] ) : rawTitle + "|" + durationMS

    array< string > artistNames = []
    string firstArtist = ""
    foreach( guy in item[ "artists" ] ){
        if( !( "name" in guy ) )
            continue
        string name = expect string( guy[ "name" ] )
        if( firstArtist == "" )
            firstArtist = name
        artistNames.append( toDisplayText( name ) )
    }

    string album = ""
    if( "album" in item && "name" in item[ "album" ] )
        album = expect string( item[ "album" ][ "name" ] )

    bool isPlaying = "is_playing" in data ? expect bool( data[ "is_playing" ] ) : false
    float position = "progress_ms" in data ? expect int( data[ "progress_ms" ] ) / 1000.0 : 0.0
    if( isPlaying )
        position += ( arrivedAt - sentAt ) / 2.0 // the answer is already a little old

    bool isNewSong = key != slNow.key

    // LRCLIB gets the original spelling, the HUD gets the readable one
    if( !( key in slLyrics.status ) || ( isNewSong && slLyrics.status[ key ] == "error" ) ){
        slLyrics.status[ key ] <- "loading"
        thread fetchLyrics( key, rawTitle, firstArtist, album, ( durationMS + 500 ) / 1000 )
    }

    slNow.key          = key
    slNow.title        = toDisplayText( rawTitle )
    slNow.artists      = shortenArtists( artistNames )
    slNow.isPlaying    = isPlaying
    slNow.position     = position
    slNow.duration     = durationMS / 1000.0
    slNow.sampledAt    = arrivedAt
    slNow.repeatState  = "repeat_state" in data ? expect string( data[ "repeat_state" ] ) : "off"
    slNow.shuffle      = "shuffle_state" in data ? expect bool( data[ "shuffle_state" ] ) : false
    slNow.smartShuffle = "smart_shuffle" in data ? expect bool( data[ "smart_shuffle" ] ) : false
    slNow.volume       = -1
    if( "device" in data && "volume_percent" in data[ "device" ] )
        slNow.volume = expect int( data[ "device" ][ "volume_percent" ] )
    slNow.active       = true

    if( isNewSong )
        slNotify( "NOW PLAYING: " + slNow.title + " by " + slNow.artists )

    return true
}

////////////////////////////////////////////////////////////////////////////////////////////////////
// LYRICS LOOKUP (LRCLIB)
////////////////////////////////////////////////////////////////////////////////////////////////////

table function askLrclib( string url, table< string, array< string > > query ){
    HttpRequest request
    request.method = HttpRequestMethod.GET
    request.url = url
    request.queryParameters = query
    request.userAgent = SL_USER_AGENT

    table result = slSendRequest( request )

    // busy or rate limited: wait as long as the server says, then try once more
    if( result.status == 429 || result.status == 503 ){
        wait max( float( expect int( result.retryAfter ) ), 1.0 ) + RandomFloat( 0.5 )
        result = slSendRequest( request )
    }

    return result
}

void function fetchLyrics( string key, string title, string artist, string album, int seconds ){
    table< string, array< string > > query = {}
    query[ "track_name" ] <- [ title ]
    query[ "artist_name" ] <- [ artist ]
    query[ "duration" ] <- [ seconds.tostring() ]
    if( album != "" )
        query[ "album_name" ] <- [ album ]

    // 1. exact match
    table result = askLrclib( "https://lrclib.net/api/get", query )
    if( result.status == 200 && useRecord( key, slDecodeObject( expect string( result.body ) ) ) )
        return

    // 2. search, keeping only versions about the same length as the Spotify one
    bool reached = result.status == 200 || result.status == 404

    array< string > titles = [ title ]
    if( simplifyTitle( title ) != title )
        titles.append( simplifyTitle( title ) )

    foreach( string candidate in titles ){
        wait 0.3

        table< string, array< string > > search = {}
        search[ "track_name" ] <- [ candidate ]
        search[ "artist_name" ] <- [ artist ]

        result = askLrclib( "https://lrclib.net/api/search", search )
        if( result.status != 200 )
            continue
        reached = true

        // search returns a bare list, which DecodeJSON can't take without a wrapper
        table wrapped = slDecodeObject( "{\"results\":" + expect string( result.body ) + "}" )
        if( !( "results" in wrapped ) )
            continue

        table best = {}
        float bestDifference = 4.01

        foreach( entry in wrapped[ "results" ] ){
            if( !( "syncedLyrics" in entry ) || !( "duration" in entry ) )
                continue
            float durationVal
            if( typeof( entry[ "duration" ] ) == "float" )
                durationVal = expect float( entry[ "duration" ] )
            else
                durationVal = float( expect int( entry[ "duration" ] ) )

            float difference = fabs( durationVal - float( seconds ) )
            
            if( difference < bestDifference ){
                best = expect table( entry )
                bestDifference = difference
            }
        }

        if( useRecord( key, best ) )
            return
    }

    slLyrics.status[ key ] <- reached ? "none" : "error"
}

// true if this record decided what to show for the song
bool function useRecord( string key, table record ){
    if( "syncedLyrics" in record ){
        string synced = expect string( record[ "syncedLyrics" ] )
        array< SLLine > parsed = parseLrc( synced )

        if( parsed.len() > 0 ){
            int letters = 0
            int unknown = 0
            foreach( SLLine line in parsed ){
                for( int i = 0; i < line.text.len(); i++ ){
                    string letter = line.text.slice( i, i + 1 )
                    if( letter != " " )
                        letters++
                    if( letter == "?" )
                        unknown++
                }
            }

            slLyrics.lines[ key ] <- parsed
            // mostly Japanese, Korean, Cyrillic and so on: a wall of ??? is no use
            slLyrics.status[ key ] <- unknown > letters * 0.4 ? "unsupported" : "ok"
            return true
        }
    }

    if( "instrumental" in record && expect bool( record[ "instrumental" ] ) ){
        slLyrics.status[ key ] <- "instrumental"
        return true
    }

    return false
}

// "Song - Remastered 2011" and "Song (feat. Someone)" -> "Song"
string function simplifyTitle( string title ){
    array< string > markers = [ " - ", " (feat", " (with ", " [feat" ]

    foreach( string marker in markers ){
        var found = title.find( marker )
        if( found != null && expect int( found ) > 0 )
            title = title.slice( 0, expect int( found ) )
    }

    return title
}

array< SLLine > function parseLrc( string lrc ){
    array< SLLine > parsed = []

    foreach( string row in split( lrc, "\n" ) ){
        string rest = strip( row )
        float start = -1.0

        // eat every leading [mm:ss.xx], skipping tags like [ar: name]
        while( rest.len() > 2 && rest.slice( 0, 1 ) == "[" && rest[1] >= 48 && rest[1] <= 57 ){
            var bracket = rest.find( "]" )
            var colon = rest.find( ":" )
            if( bracket == null || colon == null || expect int( colon ) > expect int( bracket ) )
                break

            if( start < 0.0 ){
                int minutes = rest.slice( 1, expect int( colon ) ).tointeger()
                float seconds = rest.slice( expect int( colon ) + 1, expect int( bracket ) ).tofloat()
                start = minutes * 60 + seconds
            }
            rest = strip( rest.slice( expect int( bracket ) + 1 ) )
        }

        if( start < 0.0 )
            continue

        SLLine line
        line.start = start
        line.text = toDisplayText( rest )
        parsed.append( line )
    }

    return parsed
}

////////////////////////////////////////////////////////////////////////////////////////////////////
// TEXT
////////////////////////////////////////////////////////////////////////////////////////////////////

// The game draws plain ASCII reliably (and CChain splits text byte by byte),
// so accents and curly punctuation get swapped for plain versions
string function toDisplayText( string text ){
    string result = ""
    int i = 0
    int length = text.len()

    while( i < length ){
        int first = expect int( text[i].tointeger() )
        if( first < 0 )
            first += 256

        int size = dtool_byteSliceLength( first )
        if( i + size > length )
            break

        if( size == 1 ){
            if( first >= 32 && first <= 126 )
                result += text.slice( i, i + 1 )
        } else {
            int code = first & ( 0x7F >> size )
            for( int j = 1; j < size; j++ )
                code = ( code << 6 ) | ( expect int( text[i + j].tointeger() ) & 0x3F )
            result += plainFor( code )
        }

        i += size
    }

    return result
}

string function plainFor( int code ){
    if( code >= 0xC0 && code <= 0xFF )
        return SL_LATIN1[ code - 0xC0 ]
    if( code >= 0x100 && code <= 0x17F )
        return SL_LATIN_A.slice( code - 0x100, code - 0xFF )

    if( code == 0x2018 || code == 0x2019 || code == 0x201B || code == 0x2032 || code == 0x02BC || code == 0x00B4 )
        return "'"
    if( code == 0x201C || code == 0x201D || code == 0x201E || code == 0x00AB || code == 0x00BB )
        return "\""
    if( code >= 0x2010 && code <= 0x2015 )
        return "-"
    if( code == 0x2026 )
        return "..."
    if( code == 0x00A0 || code == 0x3000 || ( code >= 0x2000 && code <= 0x200A ) )
        return " "
    if( code >= 0x2669 && code <= 0x266C )
        return "~"
    // inverted punctuation, separate accent marks and invisible characters
    if( code == 0x00A1 || code == 0x00BF || code == 0xFEFF || ( code >= 0x0300 && code <= 0x036F ) || ( code >= 0x200B && code <= 0x200F ) )
        return ""

    return "?"
}

string function shortenSongName( string title ){
    int maxLength = GetConVarInt( "SPOTIRUI_MAX_SONG_TITLE_LENGTH" )

    if( maxLength < 1 || title.len() <= maxLength )
        return title

    int lastSpace = -1
    for( int i = 0; i < maxLength; i++ ){
        if( title.slice( i, i + 1 ) == " " )
            lastSpace = i
    }

    if( lastSpace == -1 )
        lastSpace = maxLength

    return title.slice( 0, lastSpace ) + "..."
}

string function shortenArtists( array< string > artists ){
    int maxLength = GetConVarInt( "SPOTIRUI_MAX_ARTIST_LENGTH" )
    string result = ""

    for( int i = 0; i < artists.len(); i++ ){
        string addition = ( i > 0 ? ", " : "" ) + artists[i]

        // the first artist is always shown, even if the name is long
        if( i > 0 && result.len() + addition.len() > maxLength )
            return result + format( " + %i more", artists.len() - i )

        result += addition
    }

    return result
}

////////////////////////////////////////////////////////////////////////////////////////////////////
// HUD
////////////////////////////////////////////////////////////////////////////////////////////////////

void function runHud(){
    for(;;){
        if( slNow.active && !clGlobal.isMenuOpen ){
            createHud()
            updateHud()
            updateLyrics()
        } else {
            destroyHud()
            CChain_Clear( slLyrics.chain )
            slLyrics.shownIndex = SL_NOTHING_SHOWN
            slLyrics.clearAt = 0.0
        }

        wait 0.05
    }
}

var function slCreateText( float fontSize, float x, float y ){
    var rui = RuiCreate( $"ui/cockpit_console_text_top_left.rpak", clGlobal.topoCockpitHudPermanent, RUI_DRAW_COCKPIT, 0 )
    RuiSetFloat( rui, "msgFontSize", fontSize )
    RuiSetFloat( rui, "msgAlpha", 1.0 )
    RuiSetFloat( rui, "thicken", 0.0 )
    RuiSetString( rui, "msgText", "" )
    RuiSetFloat3( rui, "msgColor", <1, 1, 1> )
    RuiSetFloat2( rui, "msgPos", < x, y, 0.0 > )
    return rui
}

void function createHud(){
    if( slHud.exists )
        return

    float x = slHud.origin.x
    float y = slHud.origin.y

    slHud.title   = slCreateText( 25.0, x, y )
    slHud.artists = slCreateText( 15.0, x, y + 0.022 )
    slHud.status  = slCreateText( 15.0, x, y + 0.039 )
    slHud.bar     = slCreateText( 15.0, x - 0.001, y + 0.056 )
    slHud.credit  = slCreateText( 10.0, x, y + 0.079 )
    RuiSetString( slHud.credit, "msgText", "@drachenfruchl x @salazzie" )
    slHud.exists = true
}

void function destroyHud(){
    if( !slHud.exists )
        return

    RuiDestroy( slHud.title )
    RuiDestroy( slHud.artists )
    RuiDestroy( slHud.status )
    RuiDestroy( slHud.bar )
    RuiDestroy( slHud.credit )
    slHud.exists = false
}

// types a new song's title out letter by letter
string function slReveal( string text, int letters ){
    if( letters >= text.len() )
        return text
    return text.slice( 0, letters )
}

void function updateHud(){
    if( slHud.titleKey != slNow.key ){
        slHud.titleKey = slNow.key
        slHud.titleShownAt = Time()
    }
    int letters = ( ( Time() - slHud.titleShownAt ) / 0.05 ).tointeger()

    float position = slPosition()

    RuiSetString( slHud.title, "msgText", slReveal( shortenSongName( slNow.title ), letters ) )
    RuiSetString( slHud.artists, "msgText", slReveal( slNow.artists, letters ) )
    RuiSetString( slHud.status, "msgText", buildStatusText( position ) )
    RuiSetString( slHud.bar, "msgText", buildProgressBar( position ) )
}

string function slFormatTime( float seconds ){
    int total = seconds.tointeger()
    return format( "%i:%02i", total / 60, total % 60 )
}

string function buildStatusText( float position ){
    string text = slFormatTime( position ) + " / " + slFormatTime( slNow.duration ) + " - "

    if( slNow.volume >= 0 )
        text += slNow.volume + "% "

    text += slNow.isPlaying ? ">" : "II"

    if( slNow.repeatState == "context" )
        text += " O"
    else if( slNow.repeatState == "track" )
        text += " O°"

    if( slNow.shuffle )
        text += " X"
    else if( slNow.smartShuffle )
        text += " X°"

    return text
}

string function buildProgressBar( float position ){
    float progress = 0.0
    if( slNow.duration > 0.0 )
        progress = clamp( position / slNow.duration, 0.0, 1.0 )

    int filled = ( progress * 20 ).tointeger()
    string bar = ""

    for( int i = 0; i < 20; i++ )
        bar += i < filled ? "|" : "."

    return "[" + bar + "]"
}

////////////////////////////////////////////////////////////////////////////////////////////////////
// LYRICS DISPLAY
////////////////////////////////////////////////////////////////////////////////////////////////////

// Picks the line from Spotify's position, so pausing, seeking and skipping just work
void function updateLyrics(){
    if( !( slNow.key in slLyrics.status ) )
        return

    // hide short notices after a few seconds
    if( slLyrics.clearAt > 0.0 && Time() > slLyrics.clearAt ){
        CChain_Clear( slLyrics.chain )
        slLyrics.clearAt = 0.0
    }

    string status = slLyrics.status[ slNow.key ]
    float position = slPosition() + GetConVarFloat( "cv_spotilyrics_offset" )
    bool sameSong = slLyrics.shownKey == slNow.key

    int index = -1
    if( status == "ok" ){
        array< SLLine > lines = slLyrics.lines[ slNow.key ]
        while( index + 1 < lines.len() && lines[ index + 1 ].start <= position )
            index++

        // a tiny correction from Spotify shouldn't flash the previous line again
        int shown = slLyrics.shownIndex
        if( sameSong && shown >= 0 && shown < lines.len() && index == shown - 1 && lines[ shown ].start - position < 0.75 )
            return
    }
    else if( status == "loading" )      index = -2
    else if( status == "instrumental" ) index = -3
    else if( status == "none" )         index = -4
    else if( status == "unsupported" )  index = -5
    else                                index = -6

    if( sameSong && index == slLyrics.shownIndex )
        return

    slLyrics.shownKey = slNow.key
    slLyrics.shownIndex = index
    slLyrics.clearAt = 0.0

    string filler = GetConVarString( "cv_lrcchain_instrumentalFiller" )

    if( status == "loading" ){
        CChain_Clear( slLyrics.chain )
    }
    else if( status == "instrumental" ){
        slDrawLine( filler, true, 0.05 )
    }
    else if( status != "ok" ){
        string message = "Couldn't reach LRCLIB"
        if( status == "none" )
            message = "No synced lyrics for this song"
        else if( status == "unsupported" )
            message = "The game can't draw these lyrics"

        slDrawLine( message, false, 0.03 )
        slLyrics.clearAt = Time() + 4.0
    }
    else {
        array< SLLine > lines = slLyrics.lines[ slNow.key ]

        if( index < 0 ){
            // intro before the first line
            if( lines[0].start - position > 1.0 )
                slDrawLine( filler, true, 0.05 )
            else
                CChain_Clear( slLyrics.chain )
            return
        }

        string text = lines[ index ].text
        if( text == "" ){
            slDrawLine( filler, true, 0.05 )
            return
        }

        float lineEnd = index + 1 < lines.len() ? lines[ index + 1 ].start : slNow.duration
        float typingTime = max( lineEnd - position - GetConVarFloat( "cv_lrcchain_lineSyncBuffer" ), 0.0 )
        slDrawLine( text, false, min( typingTime / text.len(), 0.15 ) )
    }
}

// "255 128 0" -> 0..1 values, "-1 -1 -1" -> random
vector function slReadColor( string convar ){
    array< string > rgb = split( GetConVarString( convar ), " " )

    if( rgb.len() != 3 )
        return < 1.0, 1.0, 1.0 >

    if( rgb[0].tointeger() < 0 )
        return < RandomFloat( 1.0 ), RandomFloat( 1.0 ), RandomFloat( 1.0 ) >

    return < rgb[0].tofloat() / 255.0, rgb[1].tofloat() / 255.0, rgb[2].tofloat() / 255.0 >
}

void function slDrawLine( string text, bool isFiller, float charDelay ){
    CChain_Clear( slLyrics.chain )
    if( text == "" )
        return

    float fontSize = GetConVarFloat( isFiller ? "cv_lrcchain_instrumentalFontSize" : "cv_lrcchain_lyricsFontSize" )
    vector color = slReadColor( isFiller ? "cv_lrcchain_instrumentalColor" : "cv_lrcchain_lyricsColor" )

    slLyrics.chain.anchor = < GetConVarFloat( "cv_lrcchain_positionX" ), GetConVarFloat( "cv_lrcchain_positionY" ), 0.0 >

    CChain_SetString( slLyrics.chain, text )
    CChain_SetFontSize( slLyrics.chain, fontSize )

    // centre the line on the chosen position
    float xoffset = ( ( fontSize * 0.5 / GetScreenSize()[0] ) * text.len() ) / 1.72
    float yoffset = fontSize * 0.5 / GetScreenSize()[1]
    vector anchor = slLyrics.chain.anchor
    CChain_SetPos( slLyrics.chain, < anchor.x - xoffset, anchor.y + yoffset, anchor.z > )

    CChain_StartEffect( slLyrics.chain, "TYPEWRITER", [ charDelay ] )
    if( isFiller )
        CChain_StartEffect( slLyrics.chain, "BOUNCE", [ true ] )
    CChain_StartEffect( slLyrics.chain, "SHINE", [ color ] )
}
