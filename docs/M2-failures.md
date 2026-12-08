# M2 failures by cause

Generated on 2026-12-08 from `urltestdata.json` at 647 of 915 passing (268 failing). Each case is listed once, under the first cause that makes it fail. A case can have a second cause that shows only after the first is fixed, so measure again after each step. Bases were checked against a conforming parser: when our parser gets a case's base wrong, the case is listed under the base's cause. In the tables, a backtick inside a value is shown as `'`.

| Order | Cause | Cases | Where in the URL Standard |
| --- | --- | --- | --- |
| 1 | **S1**: Serializer: an empty host is not the same as no host | 19 | URL record, URL serializer |
| 2 | **S2**: Serializer: the `/.` prefix for a hostless path that starts with an empty segment | 8 | URL serializer |
| 3 | **F1**: `file:` gets an extra empty path segment after `file://` (this also breaks every `file:///` base) | 50 | file host state, path start state |
| 4 | **T1**: Harness: `searchParams` is compared with the raw query, not its `application/x-www-form-urlencoded` serialization (`qux` must give `qux=`) | 6 | test harness |
| 5 | **T2**: The `origin` of a `blob:` URL is the origin of the URL inside it (we give `null`) | 2 | origin |
| 6 | **P1**: Special paths: a final `.` or `..` segment must leave an empty last segment, and `..` after empty segments | 12 | path state, shorten a path |
| 7 | **R1**: Special scheme against a special base: `http:foo` relative to an `http` base, and ignoring extra slashes and backslashes | 14 | scheme state, special relative or authority state, special authority slashes state |
| 8 | **R2**: Relative URLs against a non-special base: a base with no host, and `///` against a base with a host | 16 | relative state, relative slash state |
| 9 | **F2**: `file:` drive letters, `localhost`, ports, and file URLs against a file base | 30 | file state, file slash state, file host state |
| 10 | **H1**: Special hosts: lowercasing, IPv4 after percent-decoding, ends-in-a-number, empty host, IPv6 with a port | 15 | host parser, IPv4 parser, port state |
| 11 | **A1**: Credentials: several `@` signs, and code points in userinfo | 6 | authority state |
| 12 | **H2**: Non-special hosts and ports: the opaque-host parser, IPv6 in brackets, ports | 43 | host parser (opaque host), port state |
| 13 | **P2**: Non-special and opaque paths: percent-encode sets, trailing spaces, `\` is not a separator, merging with a host-only base | 28 | opaque path state, path state |
| 14 | **IDNA**: Needs IDNA (domain to ASCII), so it moves to M3 | 19 | none in M2 |

## S1: Serializer: an empty host is not the same as no host (19)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 44 | `"foo://"` | `"http://example.org/foo/bar"` | `"foo:"` | `"foo://"` |
| 59 | `"foo://///////"` | `"http://example.org/foo/bar"` | `"foo:///////"` | `"foo://///////"` |
| 60 | `"foo://///////bar.com/"` | `"http://example.org/foo/bar"` | `"foo:///////bar.com/"` | `"foo://///////bar.com/"` |
| 61 | `"foo:////://///"` | `"http://example.org/foo/bar"` | `"foo://://///"` | `"foo:////://///"` |
| 368 | `"i"` | `"sc:///pa/pa"` | `"sc:/pa/i"` | `"sc:///pa/i"` |
| 373 | `"../i"` | `"sc:///pa/pa"` | `"sc:/i"` | `"sc:///i"` |
| 378 | `"/i"` | `"sc:///pa/pa"` | `"sc:/pa/pa//i"` | `"sc:///i"` |
| 383 | `"?i"` | `"sc:///pa/pa"` | `"sc:/pa/pa?i"` | `"sc:///pa/pa?i"` |
| 388 | `"#i"` | `"sc:///pa/pa"` | `"sc:/pa/pa#i"` | `"sc:///pa/pa#i"` |
| 667 | `"sc://?"` |  | `"sc:?"` | `"sc://?"` |
| 668 | `"sc://#"` |  | `"sc:#"` | `"sc://#"` |
| 735 | `"test-a-colon-slash-slash.html"` | `"a://"` | `"a:test-a-colon-slash-slash.html"` | `"a:///test-a-colon-slash-slash.html"` |
| 829 | `"data:///test"` |  | `"data:/test"` | `"data:///test"` |
| 835 | `"javascript:///test"` |  | `"javascript:/test"` | `"javascript:///test"` |
| 841 | `"mailto:///test"` |  | `"mailto:/test"` | `"mailto:///test"` |
| 847 | `"intent:///test"` |  | `"intent:/test"` | `"intent:///test"` |
| 853 | `"urn:///test"` |  | `"urn:/test"` | `"urn:///test"` |
| 859 | `"turn:///test"` |  | `"turn:/test"` | `"turn:///test"` |
| 865 | `"stun:///test"` |  | `"stun:/test"` | `"stun:///test"` |

## S2: Serializer: the `/.` prefix for a hostless path that starts with an empty segment (8)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 684 | `"non-spec:/.//"` |  | `"non-spec://"` | `"non-spec:/.//"` |
| 685 | `"non-spec:/..//"` |  | `"non-spec://"` | `"non-spec:/.//"` |
| 686 | `"non-spec:/a/..//"` |  | `"non-spec://"` | `"non-spec:/.//"` |
| 687 | `"non-spec:/.//path"` |  | `"non-spec://path"` | `"non-spec:/.//path"` |
| 688 | `"non-spec:/..//path"` |  | `"non-spec://path"` | `"non-spec:/.//path"` |
| 689 | `"non-spec:/a/..//path"` |  | `"non-spec://path"` | `"non-spec:/.//path"` |
| 694 | `""` | `"non-spec:/..//p"` | `"non-spec://p"` | `"non-spec:/.//p"` |
| 914 | `"#h"` | `"git:/.//a?q#r"` | `"git://a?q#h"` | `"git:/.//a?q#h"` |

## F1: `file:` gets an extra empty path segment after `file://` (this also breaks every `file:///` base) (50)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 114 | `"file:c:\\foo\\bar.html"` | `"file:///tmp/mock/path"` | `"file:///foo/bar.html"` | `"file:///c:/foo/bar.html"` |
| 115 | `"  File:c\|////foo\\bar.html"` | `"file:///tmp/mock/path"` | `"file://////foo/bar.html"` | `"file:///c:////foo/bar.html"` |
| 116 | `"C\|/foo/bar"` | `"file:///tmp/mock/path"` | `"file:///foo/bar"` | `"file:///C:/foo/bar"` |
| 117 | `"/C\|\\foo\\bar"` | `"file:///tmp/mock/path"` | `"file:///C\|/foo/bar"` | `"file:///C:/foo/bar"` |
| 118 | `"//C\|/foo/bar"` | `"file:///tmp/mock/path"` | `"FAIL(invalid-host)"` | `"file:///C:/foo/bar"` |
| 122 | `"file:///foo/bar.txt"` | `"file:///tmp/mock/path"` | `"file:////foo/bar.txt"` | `"file:///foo/bar.txt"` |
| 123 | `"file:///home/me"` | `"file:///tmp/mock/path"` | `"file:////home/me"` | `"file:///home/me"` |
| 125 | `"///"` | `"file:///tmp/mock/path"` | `"file:////"` | `"file:///"` |
| 126 | `"///test"` | `"file:///tmp/mock/path"` | `"file:////test"` | `"file:///test"` |
| 131 | `"test"` | `"file:///tmp/mock/path"` | `"file:////tmp/mock/test"` | `"file:///tmp/mock/test"` |
| 132 | `"file:test"` | `"file:///tmp/mock/path"` | `"file:////tmp/mock/:test"` | `"file:///tmp/mock/test"` |
| 133 | `"file:///w\|m"` |  | `"file:////w\|m"` | `"file:///w\|m"` |
| 134 | `"file:///w\|\|m"` |  | `"file:////w\|\|m"` | `"file:///w\|\|m"` |
| 135 | `"file:///w\|/m"` |  | `"file:////w\|/m"` | `"file:///w:/m"` |
| 551 | `"file:///C%3A/"` |  | `"file:////C%3A/"` | `"file:///C%3A/"` |
| 552 | `"file:///C%7C/"` |  | `"file:////C%7C/"` | `"file:///C%7C/"` |
| 561 | `"pix/submit.gif"` | `"file:///C:/Users/Domenic/Dropbox/GitHub/tmpvar/jsdom/test/level2/html…` | `"file:////C:/Users/Domenic/Dropbox/GitHub/tmpvar/jsdom/test/level2/htm…` | `"file:///C:/Users/Domenic/Dropbox/GitHub/tmpvar/jsdom/test/level2/html…` |
| 562 | `".."` | `"file:///C:/"` | `"file:///"` | `"file:///C:/"` |
| 564 | `"/"` | `"file:///C:/a/b"` | `"file:///"` | `"file:///C:/"` |
| 567 | `"//d:"` | `"file:///C:/a/b"` | `"file://d/"` | `"file:///d:"` |
| 568 | `"//d:/.."` | `"file:///C:/a/b"` | `"file://d/"` | `"file:///d:/"` |
| 571 | `""` | `"file:///test?test#test"` | `"file:////test?test"` | `"file:///test?test"` |
| 572 | `"file:"` | `"file:///test?test#test"` | `"file:////test?test"` | `"file:///test?test"` |
| 573 | `"?x"` | `"file:///test?test#test"` | `"file:////test?x"` | `"file:///test?x"` |
| 574 | `"file:?x"` | `"file:///test?test#test"` | `"file:////test?x"` | `"file:///test?x"` |
| 575 | `"#x"` | `"file:///test?test#test"` | `"file:////test?test#x"` | `"file:///test?test#x"` |
| 576 | `"file:#x"` | `"file:///test?test#test"` | `"file:////test?test#x"` | `"file:///test?test#x"` |
| 583 | `"file:///localhost//cat"` |  | `"file:////localhost//cat"` | `"file:///localhost//cat"` |
| 586 | `"/////mouse"` | `"file:///elephant"` | `"file://////mouse"` | `"file://///mouse"` |
| 587 | `"\\//pig"` | `"file://lion/"` | `"file:////pig"` | `"file:///pig"` |
| 604 | `"/c\|/foo/bar"` | `"file:///c:/baz/qux"` | `"file:///c\|/foo/bar"` | `"file:///c:/foo/bar"` |
| 618 | `"///C:/"` | `"file://host/"` | `"file:////C:/"` | `"file:///C:/"` |
| 619 | `"file:///C:/"` | `"file://host/"` | `"file:////C:/"` | `"file:///C:/"` |
| 625 | `"file:///Y:"` |  | `"file:////Y:"` | `"file:///Y:"` |
| 626 | `"file:///Y:/"` |  | `"file:////Y:/"` | `"file:///Y:/"` |
| 627 | `"file:///./Y"` |  | `"file:////Y"` | `"file:///Y"` |
| 628 | `"file:///./Y:"` |  | `"file:////Y:"` | `"file:///Y:"` |
| 630 | `"file:///y:"` |  | `"file:////y:"` | `"file:///y:"` |
| 631 | `"file:///y:/"` |  | `"file:////y:/"` | `"file:///y:/"` |
| 632 | `"file:///./y"` |  | `"file:////y"` | `"file:///y"` |
| 633 | `"file:///./y:"` |  | `"file:////y:"` | `"file:///y:"` |
| 638 | `"file:///one/two"` | `"file:///"` | `"file:////one/two"` | `"file:///one/two"` |
| 639 | `"file:////one/two"` | `"file:///"` | `"file://///one/two"` | `"file:////one/two"` |
| 641 | `"///one/two"` | `"file:///"` | `"file:////one/two"` | `"file:///one/two"` |
| 642 | `"////one/two"` | `"file:///"` | `"file://///one/two"` | `"file:////one/two"` |
| 643 | `"file:///.//"` | `"file:////"` | `"file://///"` | `"file:////"` |
| 741 | `"10.0.0.7:8080/foo.html"` | `"file:///some/dir/bar.html"` | `"file:////some/dir/10.0.0.7:8080/foo.html"` | `"file:///some/dir/10.0.0.7:8080/foo.html"` |
| 742 | `"a!@$*=/foo.html"` | `"file:///some/dir/bar.html"` | `"file:////some/dir/a!@$*=/foo.html"` | `"file:///some/dir/a!@$*=/foo.html"` |
| 893 | `"///abcdef/../"` | `"file:///"` | `"file:////"` | `"file:///"` |
| 894 | `"/\\//\\/a/../"` | `"file:///"` | `"file:///////"` | `"file://////"` |

## T1: Harness: `searchParams` is compared with the raw query, not its `application/x-www-form-urlencoded` serialization (6)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 517 | `"??a=b&c=d"` | `"http://example.org/foo/bar"` | `"http://example.org/foo/bar??a=b&c=d"` | `"http://example.org/foo/bar??a=b&c=d"` |
| 521 | `"http://foo.bar/baz?qux#foo\bbar"` |  | `"http://foo.bar/baz?qux#foo%08bar"` | `"http://foo.bar/baz?qux#foo%08bar"` |
| 522 | `"http://foo.bar/baz?qux#foo\"bar"` |  | `"http://foo.bar/baz?qux#foo%22bar"` | `"http://foo.bar/baz?qux#foo%22bar"` |
| 523 | `"http://foo.bar/baz?qux#foo<bar"` |  | `"http://foo.bar/baz?qux#foo%3Cbar"` | `"http://foo.bar/baz?qux#foo%3Cbar"` |
| 524 | `"http://foo.bar/baz?qux#foo>bar"` |  | `"http://foo.bar/baz?qux#foo%3Ebar"` | `"http://foo.bar/baz?qux#foo%3Ebar"` |
| 525 | `"http://foo.bar/baz?qux#foo'bar"` |  | `"http://foo.bar/baz?qux#foo%60bar"` | `"http://foo.bar/baz?qux#foo%60bar"` |

## T2: The `origin` of a `blob:` URL is the origin of the URL inside it (we give `null`) (2)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 703 | `"blob:https://example.com:443/"` |  | `"blob:https://example.com:443/"` | `"blob:https://example.com:443/"` |
| 704 | `"blob:http://example.org:88/"` |  | `"blob:http://example.org:88/"` | `"blob:http://example.org:88/"` |

## P1: Special paths: a final `.` or `..` segment must leave an empty last segment, and `..` after empty segments (12)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 140 | `"http://example.com/foo/."` |  | `"http://example.com/foo"` | `"http://example.com/foo/"` |
| 142 | `"http://example.com/foo/bar/.."` |  | `"http://example.com/foo"` | `"http://example.com/foo/"` |
| 149 | `"http://example.com/foo/%2e"` |  | `"http://example.com/foo"` | `"http://example.com/foo/"` |
| 152 | `"http://example.com////../.."` |  | `"http://example.com///"` | `"http://example.com//"` |
| 153 | `"http://example.com/foo/bar//../.."` |  | `"http://example.com/foo/bar/"` | `"http://example.com/foo/"` |
| 225 | `"https://example.com/aaa/bbb/%2e%2e?query"` |  | `"https://example.com/aaa?query"` | `"https://example.com/aaa/?query"` |
| 887 | `"///example.org/path"` | `"http://example.org/"` | `"http://example.org//example.org/path"` | `"http://example.org/path"` |
| 888 | `"///example.org/../path"` | `"http://example.org/"` | `"http://example.org//path"` | `"http://example.org/path"` |
| 889 | `"///example.org/../../"` | `"http://example.org/"` | `"http://example.org//"` | `"http://example.org/"` |
| 890 | `"///example.org/../path/../../"` | `"http://example.org/"` | `"http://example.org//"` | `"http://example.org/"` |
| 891 | `"///example.org/../path/../../path"` | `"http://example.org/"` | `"http://example.org//path"` | `"http://example.org/path"` |
| 892 | `"/\\/\\//example.org/../path"` | `"http://example.org/"` | `"http://example.org/////path"` | `"http://example.org/path"` |

## R1: Special scheme against a special base: `http:foo` relative to an `http` base, and ignoring extra slashes and backslashes (14)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 6 | `"http:foo.com"` | `"http://example.org/foo/bar"` | `"http://foo.com/"` | `"http://example.org/foo/foo.com"` |
| 41 | `"\\\\x\\hello"` | `"http://example.org/foo/bar"` | `"http://example.org/x/hello"` | `"http://x/hello"` |
| 48 | `"http::@c:29"` | `"http://example.org/foo/bar"` | `"http://c:29/"` | `"http://example.org/foo/:@c:29"` |
| 53 | `"http:\\\\foo.com\\"` | `"http://example.org/foo/bar"` | `"http:///foo.com/"` | `"http://foo.com/"` |
| 54 | `"http:\\\\a\\b:c\\d@foo.com\\"` | `"http://example.org/foo/bar"` | `"http:///a/b:c/d@foo.com/"` | `"http://a/b:c/d@foo.com/"` |
| 63 | `"//foo/bar"` | `"http://example.org/foo/bar"` | `"http://example.org/foo/bar"` | `"http://foo/bar"` |
| 78 | `"http:/example.com/"` | `"http://example.org/foo/bar"` | `"http://example.com/"` | `"http://example.org/example.com/"` |
| 79 | `"http:/"` | `"http://example.com/"` | `"FAIL(empty-host)"` | `"http://example.com/"` |
| 95 | `"http:example.com/"` | `"http://example.org/foo/bar"` | `"http://example.com/"` | `"http://example.org/foo/example.com/"` |
| 183 | `"http:\\\\www.google.com\\foo"` |  | `"http:///www.google.com/foo"` | `"http://www.google.com/foo"` |
| 265 | `"//www.example2.com"` | `"http://www.example.com/test"` | `"http://www.example.com/www.example2.com"` | `"http://www.example2.com/"` |
| 518 | `"http:"` | `"http://example.org/foo/bar"` | `"FAIL(empty-host)"` | `"http://example.org/foo/bar"` |
| 885 | `"///test"` | `"http://example.org/"` | `"http://example.org//test"` | `"http://test/"` |
| 886 | `"///\\//\\//test"` | `"http://example.org/"` | `"http://example.org////////test"` | `"http://test/"` |

## R2: Relative URLs against a non-special base: a base with no host, and `///` against a base with a host (16)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 366 | `"i"` | `"sc:/pa/pa"` | `"FAIL(missing-scheme)"` | `"sc:/pa/i"` |
| 371 | `"../i"` | `"sc:/pa/pa"` | `"FAIL(missing-scheme)"` | `"sc:/i"` |
| 376 | `"/i"` | `"sc:/pa/pa"` | `"FAIL(missing-scheme)"` | `"sc:/i"` |
| 381 | `"?i"` | `"sc:/pa/pa"` | `"FAIL(missing-scheme)"` | `"sc:/pa/pa?i"` |
| 669 | `"///"` | `"sc://x/"` | `"sc://x/////"` | `"sc:///"` |
| 670 | `"////"` | `"sc://x/"` | `"sc://x//////"` | `"sc:////"` |
| 671 | `"////x/"` | `"sc://x/"` | `"sc://x//////x/"` | `"sc:////x/"` |
| 690 | `"/.//path"` | `"non-spec:/p"` | `"FAIL(missing-scheme)"` | `"non-spec:/.//path"` |
| 691 | `"/..//path"` | `"non-spec:/p"` | `"FAIL(missing-scheme)"` | `"non-spec:/.//path"` |
| 692 | `"..//path"` | `"non-spec:/p"` | `"FAIL(missing-scheme)"` | `"non-spec:/.//path"` |
| 693 | `"a/..//path"` | `"non-spec:/p"` | `"FAIL(missing-scheme)"` | `"non-spec:/.//path"` |
| 695 | `"path"` | `"non-spec:/..//p"` | `"FAIL(missing-scheme)"` | `"non-spec:/.//path"` |
| 696 | `"../path"` | `"non-spec:/.//p"` | `"FAIL(missing-scheme)"` | `"non-spec:/path"` |
| 734 | `"test-a-colon-slash.html"` | `"a:/"` | `"FAIL(missing-scheme)"` | `"a:/test-a-colon-slash.html"` |
| 736 | `"test-a-colon-slash-b.html"` | `"a:/b"` | `"FAIL(missing-scheme)"` | `"a:/test-a-colon-slash-b.html"` |
| 913 | `"?q2"` | `"git:/.//a?q#r"` | `"FAIL(missing-scheme)"` | `"git:/.//a?q2"` |

## F2: `file:` drive letters, `localhost`, ports, and file URLs against a file base (30)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 84 | `"file://example:1/"` |  | `"file://example/"` | `"FAIL"` |
| 85 | `"file://example:test/"` |  | `"file://example/"` | `"FAIL"` |
| 136 | `"file:C\|/m/"` |  | `"file:///m/"` | `"file:///C:/m/"` |
| 137 | `"file:C\|\|/m/"` |  | `"file:///m/"` | `"file:///C\|\|/m/"` |
| 266 | `"file:..."` | `"http://www.example.com/test"` | `"file:///"` | `"file:///..."` |
| 268 | `"file:a"` | `"http://www.example.com/test"` | `"file:///"` | `"file:///a"` |
| 565 | `"/"` | `"file://h/C:/a/b"` | `"file://h/"` | `"file://h/C:/"` |
| 577 | `"file:\\\\//"` |  | `"file://///"` | `"file:////"` |
| 578 | `"file:\\\\\\\\"` |  | `"file://///"` | `"file:////"` |
| 579 | `"file:\\\\\\\\?fox"` |  | `"file://///?fox"` | `"file:////?fox"` |
| 580 | `"file:\\\\\\\\#guppy"` |  | `"file://///#guppy"` | `"file:////#guppy"` |
| 584 | `"file://\\/localhost//cat"` |  | `"file://///localhost//cat"` | `"file:////localhost//cat"` |
| 585 | `"file://localhost//a//../..//"` |  | `"file:////a///"` | `"file://///"` |
| 594 | `"C\|"` | `"file://host/dir/file"` | `"file://host/"` | `"file://host/C:"` |
| 595 | `"C\|"` | `"file://host/D:/dir1/dir2/file"` | `"file://host/"` | `"file://host/C:"` |
| 596 | `"C\|#"` | `"file://host/dir/file"` | `"file://host/#"` | `"file://host/C:#"` |
| 597 | `"C\|?"` | `"file://host/dir/file"` | `"file://host/?"` | `"file://host/C:?"` |
| 598 | `"C\|/"` | `"file://host/dir/file"` | `"file://host/"` | `"file://host/C:/"` |
| 599 | `"C\|\n/"` | `"file://host/dir/file"` | `"file://host/"` | `"file://host/C:/"` |
| 600 | `"C\|\\"` | `"file://host/dir/file"` | `"file://host/"` | `"file://host/C:/"` |
| 608 | `".."` | `"file://x/C:/"` | `"file://x/"` | `"file://x/C:/"` |
| 611 | `"file://[1::8]/C:/"` |  | `"FAIL(invalid-host)"` | `"file://[1::8]/C:/"` |
| 612 | `"C\|/"` | `"file://host/"` | `"file://host/"` | `"file://host/C:/"` |
| 614 | `"file:C:/"` | `"file://host/"` | `"file://host/"` | `"file://host/C:/"` |
| 616 | `"//C:/"` | `"file://host/"` | `"file://C/"` | `"file:///C:/"` |
| 617 | `"file://C:/"` | `"file://host/"` | `"file://C/"` | `"file:///C:/"` |
| 620 | `"file:/C\|/"` |  | `"file:///C\|/"` | `"file:///C:/"` |
| 621 | `"file://C\|/"` |  | `"FAIL(invalid-host)"` | `"file:///C:/"` |
| 635 | `"file://localhost//a//../..//foo"` |  | `"file:////a///foo"` | `"file://///foo"` |
| 637 | `"file:////foo"` |  | `"file://///foo"` | `"file:////foo"` |

## H1: Special hosts: lowercasing, IPv4 after percent-decoding, ends-in-a-number, empty host, IPv6 with a port (15)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 68 | `"http:[61:27]/:foo"` | `"http://example.org/foo/bar"` | `"FAIL(invalid-host)"` | `"http://example.org/foo/[61:27]/:foo"` |
| 77 | `"http://[2001::1]:80"` | `"http://example.org/foo/bar"` | `"FAIL(invalid-host)"` | `"http://[2001::1]/"` |
| 187 | `"http://foo:-80/"` |  | `"http://foo:-80/"` | `"FAIL"` |
| 277 | `"http://ExAmPlE.CoM"` | `"http://other.com/"` | `"http://ExAmPlE.CoM/"` | `"http://example.com/"` |
| 281 | `"http://[:]"` | `"http://other.com/"` | `"http://[::]/"` | `"FAIL"` |
| 321 | `"http://%30%78%63%30%2e%30%32%35%30.01"` | `"http://other.com/"` | `"FAIL(invalid-host)"` | `"http://192.168.0.1/"` |
| 322 | `"http://%30%78%63%30%2e%30%32%35%30.01%2e"` | `"http://other.com/"` | `"FAIL(invalid-host)"` | `"http://192.168.0.1/"` |
| 328 | `"http://./"` |  | `"http:///"` | `"http://./"` |
| 329 | `"http://../"` |  | `"FAIL(invalid-host)"` | `"http://../"` |
| 657 | `"http://?"` |  | `"http:///?"` | `"FAIL"` |
| 658 | `"http://#"` |  | `"http:///#"` | `"FAIL"` |
| 716 | `"http://0X7F.0.0.0X7G"` |  | `"http://0X7F.0.0.0X7G/"` | `"http://0x7f.0.0.0x7g/"` |
| 798 | `"http://foo.09.."` |  | `"FAIL(invalid-host)"` | `"http://foo.09../"` |
| 800 | `"http://foo.0x"` |  | `"http://foo.0x/"` | `"FAIL"` |
| 803 | `"https://\u0000y"` |  | `"https://y/"` | `"FAIL"` |

## A1: Credentials: several `@` signs, and code points in userinfo (6)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 50 | `"http://::@c@d:2"` | `"http://example.org/foo/bar"` | `"http://c@d:2/"` | `"http://:%3A%40c@d:2/"` |
| 276 | `"http:////////user:@google.com:99?foo"` |  | `"http:////////user:@google.com:99?foo"` | `"http://user@google.com:99/?foo"` |
| 356 | `"https://@test@test@example:800/"` | `"http://doesnotmatter/"` | `"https://test@example:800/"` | `"https://%40test%40test@example:800/"` |
| 357 | `"https://@@@example"` | `"http://doesnotmatter/"` | `"https://example/"` | `"https://%40%40@example/"` |
| 756 | `"wss:// !\"$%&'()*+,-.;<=>@[]^_'{\|}~@host/"` |  | `"FAIL(forbidden-host-code-point)"` | `"wss://%20!%22$%&'()*+,-.%3B%3C%3D%3E%40%5B%5D%5E_%60%7B%7C%7D~@host/"` |
| 758 | `"wss://joe: !\"$%&'()*+,-.:;<=>@[]^_'{\|}~@host/"` |  | `"FAIL(forbidden-host-code-point)"` | `"wss://joe:%20!%22$%&'()*+,-.%3A%3B%3C%3D%3E%40%5B%5D%5E_%60%7B%7C%7D~…` |

## H2: Non-special hosts and ports: the opaque-host parser, IPv6 in brackets, ports (43)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 317 | `"sc://faß.ExAmPlE/"` |  | `"FAIL(invalid-host)"` | `"sc://fa%C3%9F.ExAmPlE/"` |
| 330 | `"h://."` |  | `"h://"` | `"h://."` |
| 393 | `"sc://ñ.test/"` |  | `"FAIL(invalid-host)"` | `"sc://%C3%B1.test/"` |
| 394 | `"sc://%/"` |  | `"FAIL(invalid-host)"` | `"sc://%/"` |
| 395 | `"sc://@/"` |  | `"sc:/"` | `"FAIL"` |
| 396 | `"sc://te@s:t@/"` |  | `"sc://te@st@/"` | `"FAIL"` |
| 397 | `"sc://:/"` |  | `"sc:/"` | `"FAIL"` |
| 398 | `"sc://:12/"` |  | `"sc:/"` | `"FAIL"` |
| 399 | `"x"` | `"sc://ñ"` | `"FAIL(missing-scheme)"` | `"sc://%C3%B1/x"` |
| 410 | `"sc://a\\b/"` |  | `"sc://a/b/"` | `"FAIL"` |
| 505 | `"sc://\u0001\u0002\u0003\u0004\u0005\u0006\u0007\b\u000b\f\u000e\u000f…` |  | `"FAIL(invalid-host)"` | `"sc://%01%02%03%04%05%06%07%08%0B%0C%0E%0F%10%11%12%13%14%15%16%17%18%…` |
| 560 | `"asdf://%43%7C/"` |  | `"FAIL(invalid-host)"` | `"asdf://%43%7C/"` |
| 662 | `"sc://ñ"` |  | `"FAIL(invalid-host)"` | `"sc://%C3%B1"` |
| 663 | `"sc://ñ?x"` |  | `"FAIL(invalid-host)"` | `"sc://%C3%B1?x"` |
| 664 | `"sc://ñ#x"` |  | `"FAIL(invalid-host)"` | `"sc://%C3%B1#x"` |
| 665 | `"#x"` | `"sc://ñ"` | `"FAIL(missing-scheme)"` | `"sc://%C3%B1#x"` |
| 666 | `"?x"` | `"sc://ñ"` | `"FAIL(missing-scheme)"` | `"sc://%C3%B1?x"` |
| 697 | `"non-special://%E2%80%A0/"` |  | `"FAIL(invalid-host)"` | `"non-special://%E2%80%A0/"` |
| 698 | `"non-special://H%4fSt/path"` |  | `"FAIL(invalid-host)"` | `"non-special://H%4fSt/path"` |
| 699 | `"non-special://[1:2:0:0:5:0:0:0]/"` |  | `"FAIL(invalid-host)"` | `"non-special://[1:2:0:0:5::]/"` |
| 700 | `"non-special://[1:2:0:0:0:0:0:3]/"` |  | `"FAIL(invalid-host)"` | `"non-special://[1:2::3]/"` |
| 755 | `"foo:// !\"$%&'()*+,-.;<=>@[\\]^_'{\|}~@host/"` |  | `"FAIL(invalid-host)"` | `"foo://%20!%22$%&'()*+,-.%3B%3C%3D%3E%40%5B%5C%5D%5E_%60%7B%7C%7D~@hos…` |
| 757 | `"foo://joe: !\"$%&'()*+,-.:;<=>@[\\]^_'{\|}~@host/"` |  | `"FAIL(invalid-host)"` | `"foo://joe:%20!%22$%&'()*+,-.%3A%3B%3C%3D%3E%40%5B%5C%5D%5E_%60%7B%7C%…` |
| 759 | `"foo://!\"$%&'()*+,-.;=_'{}~/"` |  | `"FAIL(invalid-host)"` | `"foo://!\"$%&'()*+,-.;=_'{}~/"` |
| 827 | `"constructor://HOST:80"` |  | `"FAIL(invalid-host)"` | `"constructor://HOST:80"` |
| 833 | `"data://[:1]"` |  | `"data://[::1]"` | `"FAIL"` |
| 839 | `"javascript://[:1]"` |  | `"javascript://[::1]"` | `"FAIL"` |
| 845 | `"mailto://[:1]"` |  | `"mailto://[::1]"` | `"FAIL"` |
| 851 | `"intent://[:1]"` |  | `"intent://[::1]"` | `"FAIL"` |
| 857 | `"urn://[:1]"` |  | `"urn://[::1]"` | `"FAIL"` |
| 863 | `"turn://[:1]"` |  | `"turn://[::1]"` | `"FAIL"` |
| 869 | `"stun://[:1]"` |  | `"stun://[::1]"` | `"FAIL"` |
| 870 | `"w://x:0"` |  | `"FAIL(invalid-host)"` | `"w://x:0"` |
| 871 | `"west://x:0"` |  | `"FAIL(invalid-host)"` | `"west://x:0"` |
| 877 | `"android-app://x:0"` |  | `"FAIL(invalid-host)"` | `"android-app://x:0"` |
| 878 | `"chrome-distiller://x:0"` |  | `"FAIL(invalid-host)"` | `"chrome-distiller://x:0"` |
| 879 | `"chrome-extension://x:0"` |  | `"FAIL(invalid-host)"` | `"chrome-extension://x:0"` |
| 880 | `"chrome-native://x:0"` |  | `"FAIL(invalid-host)"` | `"chrome-native://x:0"` |
| 881 | `"chrome-resource://x:0"` |  | `"FAIL(invalid-host)"` | `"chrome-resource://x:0"` |
| 882 | `"chrome-search://x:0"` |  | `"FAIL(invalid-host)"` | `"chrome-search://x:0"` |
| 883 | `"fuchsia-dir://x:0"` |  | `"FAIL(invalid-host)"` | `"fuchsia-dir://x:0"` |
| 884 | `"isolated-app://x:0"` |  | `"FAIL(invalid-host)"` | `"isolated-app://x:0"` |
| 901 | `"non-special://host\\a"` |  | `"non-special://host/a"` | `"FAIL"` |

## P2: Non-special and opaque paths: percent-encode sets, trailing spaces, `\` is not a separator, merging with a host-only base (28)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 275 | `"javascript:alert(\" \u0001 β \")"` |  | `"javascript:alert(\" \u0001 β \")"` | `"javascript:alert(\" %01 %CE%B2 \")"` |
| 289 | `"non-special:opaque  ?hi"` |  | `"non-special:opaque  ?hi"` | `"non-special:opaque %20?hi"` |
| 290 | `"non-special:opaque  #hi"` |  | `"non-special:opaque  #hi"` | `"non-special:opaque %20#hi"` |
| 293 | `"non-special:opaque \t\t  \t#hi"` |  | `"non-special:opaque   #hi"` | `"non-special:opaque  %20#hi"` |
| 294 | `"non-special:opaque \t\t  #hi"` |  | `"non-special:opaque   #hi"` | `"non-special:opaque  %20#hi"` |
| 295 | `"non-special:opaque\t\t  \r #hi"` |  | `"non-special:opaque   #hi"` | `"non-special:opaque  %20#hi"` |
| 377 | `"/i"` | `"sc://ho/pa"` | `"sc://ho/pa//i"` | `"sc://ho/i"` |
| 400 | `"sc:\\../"` |  | `"sc:/"` | `"sc:\\../"` |
| 404 | `"wow:￿"` |  | `"wow:￿"` | `"wow:%EF%BF%BF"` |
| 607 | `".."` | `"abc://x/y/z/C:/"` | `"abc://x/y/z"` | `"abc://x/y/z/"` |
| 737 | `"test-a-colon-slash-slash-b.html"` | `"a://b"` | `"a://btest-a-colon-slash-slash-b.html"` | `"a://b/test-a-colon-slash-slash-b.html"` |
| 751 | `"non-special:cannot-be-a-base-url-\u0000\u0001\u001f\u001e~"` |  | `"non-special:cannot-be-a-base-url-\u0000\u0001\u001f\u001e~"` | `"non-special:cannot-be-a-base-url-%00%01%1F%1E~%7F%C2%80"` |
| 752 | `"non-special:cannot-be-a-base-url-!\"$%&'()*+,-.;<=>@[\\]^_'{\|}~@/"` |  | `"non-special:cannot-be-a-base-url-!\"$%&'()*+,-.;<=>@[/]^_'{\|}~@/"` | `"non-special:cannot-be-a-base-url-!\"$%&'()*+,-.;<=>@[\\]^_'{\|}~@/"` |
| 761 | `"foo://host/ !\"$%&'()*+,-./:;<=>@[\\]^_'{\|}~"` |  | `"foo://host/ !\"$%&'()*+,-./:;<=>@[/]^_'{\|}~"` | `"foo://host/%20!%22$%&'()*+,-./:;%3C=%3E@[\\]%5E_%60%7B\|%7D~"` |
| 811 | `"non-special:\u0000y"` |  | `"non-special:\u0000y"` | `"non-special:%00y"` |
| 812 | `"non-special:x/\u0000y"` |  | `"non-special:x/\u0000y"` | `"non-special:x/%00y"` |
| 815 | `"non-special:￿y"` |  | `"non-special:￿y"` | `"non-special:%EF%BF%BFy"` |
| 816 | `"non-special:x/￿y"` |  | `"non-special:x/￿y"` | `"non-special:x/%EF%BF%BFy"` |
| 896 | `"non-special:\\\\opaque"` |  | `"non-special://opaque"` | `"non-special:\\\\opaque"` |
| 897 | `"non-special:\\\\opaque/path"` |  | `"non-special://opaque/path"` | `"non-special:\\\\opaque/path"` |
| 898 | `"non-special:\\\\opaque\\path"` |  | `"non-special://opaque/path"` | `"non-special:\\\\opaque\\path"` |
| 899 | `"non-special:\\/opaque"` |  | `"non-special://opaque"` | `"non-special:\\/opaque"` |
| 900 | `"non-special:/\\path"` |  | `"non-special://path"` | `"non-special:/\\path"` |
| 902 | `"non-special://host/a\\b"` |  | `"non-special://host/a/b"` | `"non-special://host/a\\b"` |
| 903 | `"\\a"` | `"foo://foo/a"` | `"foo://foo//a"` | `"foo://foo/\\a"` |
| 904 | `"\\/a"` | `"foo://foo/a"` | `"foo://foo///a"` | `"foo://foo/\\/a"` |
| 905 | `"\\\\a"` | `"foo://foo/a"` | `"foo://foo///a"` | `"foo://foo/\\\\a"` |
| 910 | `"p"` | `"git://host?q#r"` | `"git://hostp"` | `"git://host/p"` |

## IDNA: Needs IDNA (domain to ASCII), so it moves to M3 (19)

| Case | Input | Base | We give | Expected |
| --- | --- | --- | --- | --- |
| 46 | `"http://é@é"` |  | `"FAIL(invalid-host)"` | `"http://%C3%A9@xn--9ca/"` |
| 283 | `"http://GOO​⁠﻿goo.com"` | `"http://other.com/"` | `"FAIL(invalid-host)"` | `"http://googoo.com/"` |
| 296 | `"http://www.foo。bar.com"` | `"http://other.com/"` | `"FAIL(invalid-host)"` | `"http://www.foo.bar.com/"` |
| 304 | `"http://a.b.c.XN--pokxncvks"` |  | `"http://a.b.c.XN--pokxncvks/"` | `"http://a.b.c.xn--pokxncvks/"` |
| 305 | `"http://a.b.c.Xn--pokxncvks"` |  | `"http://a.b.c.Xn--pokxncvks/"` | `"http://a.b.c.xn--pokxncvks/"` |
| 306 | `"http://10.0.0.XN--pokxncvks"` |  | `"http://10.0.0.XN--pokxncvks/"` | `"http://10.0.0.xn--pokxncvks/"` |
| 307 | `"http://10.0.0.xN--pokxncvks"` |  | `"http://10.0.0.xN--pokxncvks/"` | `"http://10.0.0.xn--pokxncvks/"` |
| 308 | `"http://Ｇｏ.com"` | `"http://other.com/"` | `"FAIL(invalid-host)"` | `"http://go.com/"` |
| 315 | `"http://你好你好"` | `"http://other.com/"` | `"FAIL(invalid-host)"` | `"http://xn--6qqa088eba/"` |
| 316 | `"https://faß.ExAmPlE/"` |  | `"FAIL(invalid-host)"` | `"https://xn--fa-hia.example/"` |
| 327 | `"http://０Ｘｃ０．０２５０．０１"` | `"http://other.com/"` | `"FAIL(invalid-host)"` | `"http://192.168.0.1/"` |
| 510 | `"ftp://%e2%98%83"` |  | `"FAIL(invalid-host)"` | `"ftp://xn--n3h/"` |
| 511 | `"https://%e2%98%83"` |  | `"FAIL(invalid-host)"` | `"https://xn--n3h/"` |
| 744 | `"file://a­b/p"` |  | `"FAIL(invalid-host)"` | `"file://ab/p"` |
| 745 | `"file://a%C2%ADb/p"` |  | `"FAIL(invalid-host)"` | `"file://ab/p"` |
| 746 | `"file://loC𝐀𝐋𝐇𝐨𝐬𝐭/usr/bin"` |  | `"FAIL(invalid-host)"` | `"file:///usr/bin"` |
| 749 | `"file://xn--/p"` |  | `"FAIL(invalid-host)"` | `"file://xn--/p"` |
| 821 | `"https://a%C2%ADb/"` |  | `"FAIL(invalid-host)"` | `"https://ab/"` |
| 824 | `"https://xn--/"` |  | `"FAIL(invalid-host)"` | `"https://xn--/"` |
