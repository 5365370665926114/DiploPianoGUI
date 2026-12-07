-- ====================================================================================
-- INTEGRATION POINT FOR THE ORIGINAL PIANO SCRIPT  (not present in this repository)
-- ====================================================================================
-- The repository used to build this project contained no piano script, so there is no
-- musical logic here and none was invented. To connect your working piano mechanism:
--
--   1. Keep its note/key logic untouched.
--   2. Wrap it in a table implementing the contract below and return it from Create().
--      (Alternative without rebuilding: before running DiploPianoGUI, execute your piano
--       script so that it sets  getgenv().DiploPianoEngine = <engine table>.)
--   3. Rebuild:  node executor/build.mjs
--
-- CONTRACT (functions are called with the engine as first argument: engine:Fn(...))
--   REQUIRED
--     engine:LoadSong(song) -> true | false, errorMessage
--         song = { id, title, artist, category, payload, payload_format }
--         `payload` is the opaque string stored in the catalog, in the ORIGINAL format of your piano.
--     engine:Play()     start playback of the loaded song; when paused (and no Resume) resume it
--     engine:Stop()     stop playback and release scheduled notes
--   OPTIONAL (the GUI enables the matching controls only if they exist)
--     engine:Pause(), engine:Resume(), engine:Next(), engine:Previous()
--     engine:GetPlaybackState() -> { state = "playing"|"paused"|"stopped"|"finished",
--                                    position = seconds?, duration = seconds? }   (progress bar needs both numbers)
--     engine:SetVolume(v)   v in [0,1]  (volume buttons appear only if present)
--     engine:OnNote(callback) -> connection|function   callback(noteName) e.g. "C4" or "F#3"
--                                    (the piano visualisation only reflects notes reported here)
--     engine:Cleanup()      called on shutdown
-- ====================================================================================
local OriginalPiano = {}

-- Return nil while no original engine is wired in: the GUI then refuses to play (and
-- counts nothing) with a clear message, instead of faking playback.
function OriginalPiano.Create()
	return nil
end

return OriginalPiano
