import WHATWGURL
print(WebAddress.parse("file://test", base: WebAddress.parse("file:///tmp/mock/path"))?.href ?? "FAIL")
print(WebAddress.parse("file://test")?.href ?? "FAIL")
