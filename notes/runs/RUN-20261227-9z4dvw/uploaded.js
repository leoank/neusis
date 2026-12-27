// The upload state of every path on stdin's list file, from macOS: `osascript -l JavaScript uploaded.js LIST`.
ObjC.import('Foundation')
function run(argv) {
  const text = $.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js
  const count = {}
  for (const path of text.split('\n')) {
    if (!path) continue
    const value = Ref()
    $.NSURL.fileURLWithPath(path).getResourceValueForKeyError(value, $.NSURLUbiquitousItemIsUploadedKey, null)
    const v = value[0].isNil() ? 'unknown' : value[0].js ? 'uploaded' : 'waiting'
    count[v] = (count[v] || 0) + 1
  }
  return JSON.stringify(count)
}
