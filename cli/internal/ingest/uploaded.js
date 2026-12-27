// The paths, of the JSON list in the file argv[0], that a cloud's app has not uploaded yet.
ObjC.import('Foundation')
function run(argv) {
  const text = $.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js
  return JSON.stringify(JSON.parse(text).filter(path => {
    const value = Ref()
    $.NSURL.fileURLWithPath(path).getResourceValueForKeyError(value, $.NSURLUbiquitousItemIsUploadedKey, null)
    return !value[0].isNil() && !value[0].js
  }))
}
