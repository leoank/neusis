#!/bin/bash
# For every file of an event's copy in Drive: what macOS says of its upload, beside the ID Google Drive gave it.
# Usage: idcheck.sh DRIVE-EVENT-FOLDER...   Reads only; events are numbered, not named.
set -euo pipefail
/usr/bin/osascript -l JavaScript - "$@" <<'JS'
ObjC.import('Foundation'); ObjC.import('sys/xattr')
function run(dirs) {
  const fm = $.NSFileManager.defaultManager, key = 'NSURLUbiquitousItemIsUploadedKey', out = []
  for (const d of dirs) {
    const e = fm.enumeratorAtPath(d), n = {}
    for (let p; !(p = e.nextObject).isNil();) {
      const url = $.NSURL.fileURLWithPath(d + '/' + p.js), dir = Ref()
      fm.fileExistsAtPathIsDirectory(url.path, dir); if (dir[0]) continue
      const v = Ref(); url.getResourceValueForKeyError(v, key, null)
      const a = fm.attributesOfItemAtPathError(url.path, null).objectForKey('NSFileExtendedAttributes')
      const id = a.isNil() ? $() : a.objectForKey('com.google.drivefs.item-id#S')
      const s = id.isNil() ? 'none' : $.NSString.alloc.initWithDataEncoding(id, 4).js
      const k = (v[0] && !v[0].isNil() && v[0].js ? 'uploaded' : 'waiting') + ', id ' + (s === 'none' ? s : s.startsWith('local') ? 'local' : 'from Google')
      n[k] = (n[k] || 0) + 1
    }
    out.push('event ' + (out.length + 1) + ': ' + JSON.stringify(n))
  }
  return out.join('\n')
}
JS
