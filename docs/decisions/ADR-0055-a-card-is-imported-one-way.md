# ADR-0055: A card is imported one way, by content, and is safe to format when a second copy is confirmed

Status: proposed
Date: 2026-12-27

## Context
Ank wants photos from a camera's card and music from a player's card under `neusis`. Two scripts did the
photos of one trip: they moved files by default, compared nothing, and skipped a file when its name was
there. Names repeat: the camera's counter starts again, and 42 raw files of the library have the name of
another picture. The same picture was also in two events, since nothing knew what had been imported.

A sync in both directions would be wrong for a camera: a picture thrown away on the Mac would come back
from the card, or be deleted there before there is a second copy. Those who do this for a living copy and
never move, compare checksums, copy to two places, and format in the camera once two copies are verified.

The second copy is a folder of the Google Drive app. macOS says per file whether it is uploaded, for
7 337 files in 16 s, with no download and no login ([[EXP-20261227-9yt04c]]).

## Decision
**Both**
- One way per command. Nothing is ever deleted on a card, nor overwritten in the library by an import, and
  nothing on a camera's card is changed.
- A copy is read back from the disk and compared by SHA-256 before it gets its name.
- What was imported is remembered by content in a file in the library, so a picture that was thrown away
  does not come back. A file imported before the tool is recognised by comparing it with the library's.

**`neusis photos`** (`neusis.photos`, a home capability): `status`, `check`, `import`, `backup`.
- An event is a folder, `2026-08-28 - Raksha bandhan`, with `raw/`, `jpeg/` and `video/`; a trip has
  `day-NN_YYYY-MM-DD/` between. An existing event of that name and year is continued under its old name.
- A new file is `20260828_130416_DSC04167.ARW`: the time the camera wrote, then the camera's name.
  Existing files are not renamed. A video's sidecar goes with it.
- A `Music` folder beside the camera's is not looked at: the covers in it are no pictures.
- A date far from the rest of the card, in the future or missing is shown as doubtful.
- `check` compares the library with this layout and changes nothing: a file in the wrong folder or day, one
  that is there twice, a dead link. Old names and folders like `selected` are allowed, and noted.
- `backup` clones events into a second folder and never deletes there. A card is safe to format when all
  of it is imported and the copies are there, uploaded where the folder is a cloud's.

**`neusis music`** (`neusis.music`): `status`, `import` from the player's card, `export` to it, `tag`, `organize`.
- They are two commands, each adding only. A track removed on one side is not removed on the other, nor
  brought back; `status` lists what only one side has.
- A track is the same when its sound is, whatever its tags, its name and its folder are, so correcting a tag
  makes no second copy, and it keeps the path it has on the other side.
- `organize` names the library's files after their tags: `Rockstar (2011)/04. Kun Faya Kun.flac`, by album, since
  a film's songs have a singer each, and `Singles/Anuv Jain - Inaam.flac` for one that is an album of its own.
- A card without any song was formatted, or is another: `export` gives it all of them, those removed before too.
- `export` puts a track with other tags or another cover in the place of the card's. This is the one thing a
  command replaces: only by the same sound, after a yes, and once the new file is read back and found right.
  Tags are corrected in the library, never on the card, so there are always two copies.
- `tag` fills in tags and covers, and with `--refresh` replaces the artists, the album artist, the genre and
  the cover. A song is found by its ISRC at Deezer, which had the right recording for 89 songs of 89 but a
  compilation as its album for a fifth of them, and by title and album in iTunes' catalogue of India, which
  had the file's album for 73 ([[EXP-20261227-af6ekg]]). So a recording says who performs, and an album's cover and
  names are taken only from the album the file is on, or from an earlier one when the file's is a compilation.
- A cover becomes a baseline JPEG of at most 1000 pixels: small players show no progressive one, and 33 of
  the 89 were. The screen of Ank's player has 360; the library is looked at on a computer too.
- `tag` shows what would change and asks before it writes, into a copy that takes the file's place when its
  sound is the same. TagLib writes the tags, built into the program; beets and a fingerprint would be for
  songs without an ISRC and without a title, and there are none.

## Consequences
- Formatting stays a step by hand, in the camera.
- A picture edited in place is not copied to the second folder again; `backup` lists it.
- Whether the backup holds a file is judged by event, path and size, as its content is not on the Mac.
- Albums in Google Photos are not part of this yet. An album is always of copies there, by the website's
  import from Drive too, and they count against the storage in both. The API cannot import from Drive; it
  takes uploads, and makes albums only of what the same program uploaded.
