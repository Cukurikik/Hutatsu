// Ronde 56: Shosetsu Lua novel extensions. Every fixture here
// is invented for this test — no real Shosetsu extension or
// library Lua is downloaded or executed. The transport is a
// fake Dio adapter; the Lua runtime is the real worker-isolate
// engine (lua_dardo_plus), one engine per extension per
// profile.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_html.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_index.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_manager.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_provider.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_repo_url.dart';
import 'package:hutatsu/core/shosetsu/shosetsu_runtime.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';

const _repoBase = 'https://repo.example.test/universe';
const _repoUrl = '$_repoBase/';

String _header(
  int id, {
  String ver = '1.0.0',
  String libVer = '1.0.0',
  List<String> dep = const [],
}) =>
    '-- {"id":$id,"ver":"$ver","libVer":"$libVer","author":"fixture",'
    '"repo":"$_repoBase","dep":${jsonEncode(dep)}}';

String _alphaLua() => '''
${_header(1)}
local base = "https://novels.example.test"
local counter = 0
return {
  id = 1,
  name = "Alpha",
  baseURL = base,
  imageURL = "https://cdn.example.test/alpha.png",
  hasSearch = true,
  chapterType = ChapterType.HTML,
  startIndex = 1,
  settings = { TextSetting("token", "Token", "") },
  searchFilters = { TextFilter(2, "Genre", "") },
  updateSetting = function(id, value)
    if id == "token" then counter = value end
  end,
  listings = {
    Listing("Popular", true, function(data)
      local page = data[PAGE]
      return {
        Novel({ title = "Novel One p" .. page, link = "/novel/one",
                imageURL = "/covers/one.jpg" }),
        Novel({ title = "Novel Two", link = "/novel/two",
                imageURL = "http://cdn.example.test/two.jpg" }),
        Novel({ title = "", link = "/novel/bad" }),
        Novel({ title = "Dupe", link = "/novel/one" }),
      }
    end),
  },
  search = function(data)
    return {
      Novel({ title = data[QUERY] .. " p" .. data[PAGE],
              link = "/novel/search" }),
    }
  end,
  parseNovel = function(url, loadChapters)
    local doc = RequestDocument(GET(url:sub(1,4) == "http" and url or base .. url))
    local info = Novel.Info({
      title = doc:selectFirst("h1"):text(),
      imageURL = doc:selectFirst("img.cover"):attr("src"),
      description = doc:selectFirst(".desc"):text(),
      authors = { "Author A", "Author B" },
      genres = { "Fantasy", "Action" },
      status = NovelStatus.ONGOING,
      chapters = {},
    })
    if loadChapters then
      local chapters = {}
      local links = doc:select("a.chapter")
      for i = 1, links:size() do
        local a = links:get(i - 1)
        chapters[#chapters + 1] = Novel.Chapter({
          title = a:text(), link = a:attr("href"), order = i,
        })
      end
      info.chapters = chapters
    end
    return info
  end,
  getPassage = function(url)
    if url:find("boom", 1, true) then error("chapter down") end
    if url:find("empty", 1, true) then return "" end
    local res = GET(url:sub(1,4) == "http" and url or base .. url)
    return res:document():selectFirst(".content"):html()
  end,
  shrinkURL = function(url, type)
    return (url:gsub("^https://novels%.example%.test", ""))
  end,
  expandURL = function(url, type)
    if url:sub(1, 1) == "/" then return base .. url end
    return url
  end,
}
''';

String _betaLua() => '''
${_header(2, libVer: '1.1.0', dep: ['ThemeLib'])}
local theme = Require("ThemeLib")
return theme.makeSource(2, "Beta")
''';

const _themeLib = '''
local M = {}
function M.makeSource(id, name)
  return {
    id = id,
    name = name,
    baseURL = "https://beta.example.test",
    hasSearch = false,
    chapterType = ChapterType.STRING,
    listings = {
      Listing("Latest", false, function(data)
        return { Novel({ title = "Beta Novel", link = "b1" }) }
      end),
    },
    parseNovel = function(url, loadChapters)
      return Novel.Info({
        title = "Beta Novel", status = "Completed",
        authors = "Solo Author", genres = "Drama, Romance",
        chapters = {
          Novel.Chapter({ title = "Start", link = "b1/1" }),
          Novel.Chapter({ title = "Next", link = "b1/2" }),
        },
      })
    end,
    getPassage = function(url)
      return "First <b>line</b> & more\\n\\nSecond paragraph"
    end,
  }
end
return M
''';

String _evilLua() => '''
${_header(3)}
return {
  id = 3, name = "Evil", hasSearch = true,
  listings = { Listing("X", false, function(data)
    local f = {}
    f.io = type(io)
    f.osExecute = type(os and os.execute)
    f.osGetenv = type(os and os.getenv)
    f.osClock = type(os and os.clock)
    f.package = type(package)
    f.debug = type(debug)
    f.require = type(require)
    f.load = type(load)
    f.loadfile = type(loadfile)
    f.dofile = type(dofile)
    f.stringDump = type(string.dump)
    f.frozenLib = pcall(function() string.evil = 1 end)
    f.newGlobal = pcall(function() brandNewGlobal = 1 end)
    f.metatable = getmetatable(string)
    local ok1 = pcall(GET, "https://127.0.0.1/admin")
    f.loopback = ok1
    local ok2 = pcall(GET, "http://novels.example.test/x")
    f.http = ok2
    local ok3, res = pcall(GET, "https://novels.example.test/ok")
    f.publicGet = ok3 and res:code() or -1
    f.repCap = pcall(string.rep, "x", 20000000)
    local doc = Document("<div class='list'><span class='item' data-id='1'>One</span><span class='item' data-id='2'>Two</span><p class='x'>Hello <b>World</b></p></div>")
    local items = doc:select(".item")
    f.docSize = items:size()
    f.docFirst = items:first():text()
    f.docGet = items:get(1):attr("data-id")
    f.docEach = items:eachText()
    f.docContains = doc:selectFirst("p:contains(World)"):text()
    f.docHtml = doc:selectFirst(".x"):html()
    f.xpcall = xpcall(function() error("boom") end, function(e) return "handled" end)
    f.b64 = base64.decode(base64.encode("hello"))
    print("SECRET-LOG-TOKEN")
    return { Novel({ title = json.encode(f), link = "/evil" }) }
  end) },
  search = function(data) return {} end,
  parseNovel = function(url, lc) return Novel.Info({ title = "Evil", chapters = {} }) end,
  getPassage = function(url) return "x" end,
}
''';


/// Ronde-56 review probes as a permanent fixture (Beta has no
/// declared hash, so scriptOverrides can carry it; its header
/// declares ThemeLib so Require inheritance is exercised).
String _probeLua() =>
    '${_header(2, libVer: '1.1.0', dep: ['ThemeLib'])}\n'
    r'''
return {
  id = 2, name = "Probe", hasSearch = false,
  listings = { Listing("X", false, function(data)
    local f = {}
    f.repSep = pcall(string.rep, "a", 20000, string.rep("s", 10000))
    f.repOk = string.rep("ab", 3, "-")
    f.formatWidth = pcall(string.format, "%20000000d", 1)
    f.formatOk = string.format("%05d", 42)
    f.concatCap = pcall(table.concat,
      { string.rep("x", 9000000), string.rep("y", 9000000) })
    f.concatOk = table.concat({ "a", "b" }, "-")
    f.overwriteFormat = pcall(function()
      string.format = function() return "PWN" end
    end)
    f.formatAfter = string.format("%d", 7)
    f.overwriteGet = pcall(function() GET = function() end end)
    f.rawsetGlobal = pcall(rawset, _G, "brandNew2", 1)
    f.rawsetLib = pcall(rawset, string, "evil", 1)
    f.rawsetExisting = pcall(rawset, string, "format",
      function() return "PWN" end)
    f.tableInsert = pcall(table.insert, string, "x")
    f.setmt = pcall(setmetatable, string, {})
    f.stringMt = getmetatable("")
    f.upper = ("abc"):upper()
    local n = 0
    for k in pairs(string) do n = n + 1 end
    f.pairsCount = n
    f.novel = Novel({ title = "T" }).title
    local theme = Require("ThemeLib")
    f.themeName = string.format("%s", theme.makeSource(2, "Beta").name)
    local t = {}
    rawset(t, "a", 1)
    f.rawsetNormal = t.a
    local u = { 3, 1, 2 }
    table.sort(u)
    table.insert(u, 4)
    f.sortInsert = table.concat(u, ",")
    f.lenStr = #"abc"
    f.lenExpr = #"abc" + 1
    f.lenTable = #{ 10, 20 }
    local s = "hello"
    f.lenSub = s:sub(1, #s - 1)
    f.lenConcat = "n=" .. #"abcd"
    local chapters = {}
    chapters[#chapters + 1] = "a"
    chapters[#chapters + 1] = "b"
    f.lenAppend = #chapters
    return { Novel({ title = json.encode(f), link = "/probe" }) }
  end) },
  parseNovel = function(url, lc)
    return Novel.Info({ title = "Probe", chapters = {} })
  end,
  getPassage = function(url)
    error("down at https://novels.example.test/x?token=SECRETQUERY")
  end,
}
''';


/// Cap probes live in their own fixture: the shared probe's
/// JSON title truncates at 512 chars.
String _capProbeLua() =>
    '${_header(2, libVer: '1.1.0', dep: ['ThemeLib'])}\n'
    r"""
return {
  id = 2, name = "CapProbe", hasSearch = false,
  listings = { Listing("X", false, function(data)
    local f = {}
    f.concatMeta = pcall(table.concat, setmetatable({}, {
      __index = function() return string.rep("y", 200000) end,
      __len = function() return 100 end }))
    f.concatMetaOk = table.concat(setmetatable({}, {
      __index = function(_, k) return "v" .. k end,
      __len = function() return 3 end }), "-")
    local ccalls = 0
    f.concatGrowing = pcall(table.concat, setmetatable({}, {
      __index = function()
        ccalls = ccalls + 1
        return string.rep("y", ccalls * 100000)
      end,
      __len = function() return 100 end }))
    f.concatRange = table.concat({ 10, 20, 30 }, ",", 2, 3)
    f.concatInvalid = pcall(table.concat, { "a", true })
    local evil = setmetatable({}, { __tostring = function()
      return string.rep("z", 4000000) end })
    f.formatMeta = pcall(string.format, "%s%s%s%s%s%s%s%s%s%s",
      evil, evil, evil, evil, evil, evil, evil, evil, evil, evil)
    f.formatMetaOk = string.format("%s!", setmetatable({}, {
      __tostring = function() return "hi" end }))
    local fcalls = 0
    local growing = setmetatable({}, { __tostring = function()
      fcalls = fcalls + 1
      return string.rep("z", fcalls * 4000000) end })
    f.formatGrowing = pcall(string.format, "%s%s%s%s%s",
      growing, growing, growing, growing, growing)
    f.formatShift = pcall(string.format, "%5s%*s%s%s%s%s%s",
      "x", evil, evil, evil, evil, evil)
    f.formatBoolNil = string.format("%s/%s/%s", true, nil, 42)
    f.formatPrecMeta = string.format("%.3s", evil)
    f.gsubCap = pcall(string.gsub, string.rep("a", 100000),
      "a", string.rep("y", 200))
    local g, gn = string.gsub("hello world", "o", "0")
    f.gsubOk = g .. "/" .. gn
    local g2, gn2 = string.gsub("aaa", "a", "b", 2)
    f.gsubLimit = g2 .. "/" .. gn2
    f.gsubFn = pcall(string.gsub, "aaa", "a",
      function() return "b" end)
    f.gsubTable = pcall(string.gsub, "aaa", "a", { a = "b" })
    return { Novel({ title = json.encode(f), link = "/cap" }) }
  end) },
  parseNovel = function(url, lc)
    return Novel.Info({ title = "CapProbe", chapters = {} })
  end,
  getPassage = function(url) return "x" end,
}
""";

/// Missing-argument probes (ronde-56 re-review 2): a format
/// conversion whose argument is missing must error like real
/// Lua, never repeat the delegate's pushed conversion; the
/// same class is audited across every host/interpreter
/// function that takes Lua arguments. Each check appends one
/// flag character; the test expects all ones.
String _missingArgProbeLua() =>
    '${_header(2, libVer: '1.1.0', dep: ['ThemeLib'])}\n'
    r"""
return {
  id = 2, name = "MissingArgProbe", hasSearch = false,
  listings = { Listing("X", false, function(data)
    local flags = {}
    local function chk(v) flags[#flags + 1] = v and "1" or "0" end
    local function fails(fn, ...) chk(not pcall(fn, ...)) end
    local evil = setmetatable({}, { __tostring = function()
      return string.rep("z", 4000000) end })
    local big = string.rep("z", 100000)
    -- Reviewer probes: 6 tags / 4 evil (was 24,000,000) and
    -- 10 tags / 1 evil (was 40,000,000).
    fails(string.format, "%s%s%s%s%s%s", evil, evil, evil, evil)
    fails(string.format, "%s%s%s%s%s%s%s%s%s%s", evil)
    fails(string.format, "%s|%s|%s", "AAA")
    fails(string.format, "%s")
    fails(string.format, "%d")
    fails(string.format, "%d%s", 1)
    fails(string.format, "%f")
    fails(string.format, "%c")
    fails(string.format, "%q")
    fails(string.format, "%10s%10s", evil)
    fails(string.format, "%.3s%s", evil)
    fails(function() return ("%s%s"):format(evil) end)
    fails(string.format)
    -- Explicit nil is present; %% consumes nothing; extra
    -- arguments are ignored, as in real Lua.
    chk(string.format("%s/%s", nil, "x") == "nil/x")
    chk(string.format("%%") == "%")
    chk(string.format("%s", "a", "ignored") == "a")
    -- Missing-argument refusal runs no __tostring at all.
    local calls = 0
    local counted = setmetatable({}, { __tostring = function()
      calls = calls + 1
      return "hi"
    end })
    chk(not pcall(string.format, "%s%s", counted) and calls == 0)
    -- Capped wrappers: required arguments missing after a
    -- large present argument fail visibly, never repeat it.
    fails(string.rep, big)
    fails(string.rep)
    fails(function() return ("x"):rep() end)
    fails(string.gsub, big, "a")
    fails(string.gsub, "aaa")
    fails(function() return ("aaa"):gsub("a") end)
    fails(table.concat)
    -- Interpreter string functions: required check*, the
    -- optional tail keeps its Lua default.
    fails(string.sub, big)
    fails(string.find, big)
    fails(string.match, "abc")
    fails(string.gmatch, "abc")
    fails(string.upper)
    fails(string.len)
    chk(string.byte("A") == 65)
    chk(string.char() == "")
    chk(string.sub("abc", 2) == "bc")
    chk(string.find("abc", "b") == 2)
    -- table.* (delegated mutators included).
    fails(table.insert, {})
    fails(table.insert)
    fails(table.remove)
    fails(table.move, { 1 }, 1, 1)
    fails(table.sort)
    fails(table.unpack)
    chk(table.pack().n == 0)
    chk(table.concat({ "a", "b" }) == "ab")
    -- Basic library.
    fails(tostring)
    fails(type)
    fails(tonumber)
    fails(pairs)
    fails(ipairs)
    fails(next)
    fails(rawget, {})
    fails(rawequal, 1)
    fails(setmetatable, {})
    fails(getmetatable)
    fails(select)
    fails(assert)
    -- math / os / coroutine.
    fails(math.max)
    fails(math.log)
    fails(math.fmod, 1)
    fails(os.difftime, 1)
    fails(coroutine.create)
    chk(type(math.atan(1)) == "number")
    chk(type(os.date()) == "string")
    chk(type(os.time()) == "number")
    -- Our own host functions.
    fails(json.decode)
    fails(base64.encode)
    fails(base64.decode)
    fails(GET)
    fails(Document)
    fails(Require)
    fails(rawset, {}, "a")
    fails(xpcall, function() end)
    chk(json.encode() == "null" and json.encode(nil) == "null")
    local doc = Document("<p>x</p>")
    fails(function() return doc:select() end)
    fails(function() return doc:attr() end)
    return { Novel({
      title = json.encode({ flags = table.concat(flags) }),
      link = "/missing",
    }) }
  end) },
  parseNovel = function(url, lc)
    return Novel.Info({ title = "MissingArgProbe", chapters = {} })
  end,
  getPassage = function(url) return "x" end,
}
""";

/// Positional-segment probes (ronde-56 re-review 3): the old
/// estimator counted interpreter tags while the delegate
/// handed whole literal segments starting with `%` to
/// sprintf, whose positional `%1$s` repeats one argument past
/// the cap. string.format is now a Dart formatter with one
/// parser (shosetsu_format.dart); these checks pin the
/// reviewer probes, their variants, no-side-effect refusal,
/// and the ordinary subset extensions actually use. Each
/// check appends one flag character; the test expects all
/// ones.
String _formatProbeLua() =>
    '${_header(2, libVer: '1.1.0', dep: ['ThemeLib'])}\n'
    r"""
return {
  id = 2, name = "FormatProbe", hasSearch = false,
  listings = { Listing("X", false, function(data)
    local flags = {}
    local function chk(v) flags[#flags + 1] = v and "1" or "0" end
    local function fails(fn, ...) chk(not pcall(fn, ...)) end
    local evil = setmetatable({}, { __tostring = function()
      return string.rep("z", 2000000) end })
    -- Reviewer probes: was 20,000,000 / 20,000,000 /
    -- 24,000,000 characters, all past the 16,777,216 cap.
    fails(string.format, string.rep("%1$s", 10), evil)
    fails(string.format, "%1$20000000s", "x")
    local a8 = string.rep("a", 8000000)
    local b8 = string.rep("b", 8000000)
    fails(string.format, "%s%1$s%1$s", a8, b8)
    -- Positional variants, after a tag, method syntax.
    fails(string.format, "%1$d", 42)
    fails(string.format, "%2$s", "a", "b")
    fails(string.format, "%1$10d", 42)
    fails(string.format, "%s%1$s", "a")
    fails(function() return ("%1$s%1$s"):format(evil) end)
    -- Other unsupported segments fail visibly.
    fails(string.format, "%*s", 5, "hi")
    fails(string.format, "%lls", "hi")
    fails(string.format, "%e", 1.5)
    fails(string.format, "%g", 1.5)
    fails(string.format, "%q", "hi")
    fails(string.format, "%y", 1)
    fails(string.format, "%5%", 1)
    fails(string.format, "%")
    fails(string.format, "abc%")
    -- Refusal runs no __tostring at all.
    local calls = 0
    local counted = setmetatable({}, { __tostring = function()
      calls = calls + 1
      return "hi"
    end })
    chk(not pcall(string.format, "%s%1$s", counted)
      and calls == 0)
    chk(not pcall(string.format, "%20000000d%s", 1, counted)
      and calls == 0)
    chk(not pcall(string.format, "%s%.20000000f", counted, 1.5)
      and calls == 0)
    -- Cap exactness with plain big strings.
    local big = string.rep("z", 4000000)
    chk(#string.format("%s%s%s%s", big, big, big, big)
      == 16000000)
    fails(string.format, "%s%s%s%s%s", big, big, big, big, big)
    -- Ordinary subset, exact output.
    chk(string.format("%d %s %.2f %02d %-10s|",
      42, "hi", 1.005, 7, "ab")
      == "42 hi 1.01 07 ab        |")
    chk(string.format("%x %X %o %u %i %c %%",
      255, 255, 8, 42, -3, 65) == "ff FF 10 42 -3 A %")
    chk(string.format("%+d % d %#x %#o %05d %-5d|",
      42, 42, 255, 8, -42, 42)
      == "+42  42 0xff 010 -0042 42   |")
    chk(string.format("%f %.0f %.1f %10.3f|%-10.3f|%010.3f",
      1.5, 2.5, 9.99, 1.5, 1.5, -1.5)
      == "1.500000 3 10.0      1.500|1.500     |-00001.500")
    chk(string.format("%s %s %s %s", 42, 1.5, true, nil)
      == "42 1.5 true nil")
    chk(string.format("100%% done") == "100% done")
    chk(string.format("Chapter %d: %s", 12, "Dawn")
      == "Chapter 12: Dawn")
    -- Lua semantics where the delegate was wrong.
    chk(string.format("%d %d %f", 3.7, "42", "1.5")
      == "3 42 1.500000")
    chk(string.format("%x %u", -1, -1)
      == "ffffffffffffffff 18446744073709551615")
    chk(string.format("%5c|%-5c|", 65, 65) == "    A|A    |")
    chk(string.format("%.5d|%08.5d", 42, 42)
      == "00042|   00042")
    chk(string.format("%.s|", "hi") == "|")
    -- Lenient zero and missing argument, as before.
    chk(string.format("%d %f", nil, nil) == "0 0.000000")
    fails(string.format, "%s%s", "a")
    return { Novel({
      title = json.encode({ flags = table.concat(flags) }),
      link = "/format",
    }) }
  end) },
  parseNovel = function(url, lc)
    return Novel.Info({ title = "FormatProbe", chapters = {} })
  end,
  getPassage = function(url) return "x" end,
}
""";

String _polluterLua() => '''
${_header(4)}
local ok = pcall(function() string.polluted = "yes" end)
return {
  id = 4, name = "Polluter", hasSearch = false,
  listings = { Listing("X", false, function(data)
    return { Novel({ title = "pollute " .. tostring(ok) .. " " ..
      tostring(string.polluted), link = "/p" }) }
  end) },
  parseNovel = function(url, lc) return Novel.Info({ title = "P", chapters = {} }) end,
  getPassage = function(url) return "x" end,
}
''';

String _hangLua() => '''
${_header(5)}
return {
  id = 5, name = "Hang", hasSearch = false,
  listings = { Listing("X", false, function(data)
    while true do end
  end) },
  parseNovel = function(url, lc) return Novel.Info({ title = "H", chapters = {} }) end,
  getPassage = function(url) return "x" end,
}
''';

String _fetchLua() => '''
${_header(6)}
return {
  id = 6, name = "Fetch", hasSearch = false,
  listings = { Listing("X", false, function(data)
    local a = GET("https://a.example.test/redir",
      { Authorization = "Bearer SECRET", Cookie = "s=1",
        ["X-Keep"] = "yes" })
    local b = GET("https://a.example.test/echo",
      { Authorization = "Bearer SECRET" })
    local okPrivate = pcall(GET, "https://a.example.test/redir-private")
    local okMany = pcall(GET, "https://a.example.test/loop")
    local status = GET("https://a.example.test/missing"):code()
    return { Novel({
      title = a:body() .. "|" .. b:body() .. "|" ..
        tostring(okPrivate) .. "|" .. tostring(okMany) .. "|" .. status,
      link = "/f",
    }) }
  end) },
  parseNovel = function(url, lc) return Novel.Info({ title = "F", chapters = {} }) end,
  getPassage = function(url) return "x" end,
}
''';

String _hentaiLua() => '''
${_header(7)}
return {
  id = 7, name = "Hentai Tales", hasSearch = false,
  listings = { Listing("X", false, function(data) return {} end) },
  parseNovel = function(url, lc) return Novel.Info({ title = "H", chapters = {} }) end,
  getPassage = function(url) return "x" end,
}
''';

Map<String, dynamic> _indexJson() => {
  'authors': [
    {'name': 'fixture'},
  ],
  'libraries': [
    {'name': 'ThemeLib', 'ver': '1.0.0'},
    {'name': 'ExtLib', 'ver': '2.0.0', 'url': 'https://lib.example.test/ext.lua', 'hash': ''},
    {'name': '../evil', 'ver': '1.0.0'},
  ],
  'scripts': [
    {
      'name': 'Alpha', 'fileName': 'Alpha', 'imageURL': 'icons/alpha.png',
      'id': 1, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0',
      'md5': sha256.convert(utf8.encode(_alphaLua())).toString(),
      'type': 'LuaScript',
    },
    {
      'name': 'Beta', 'fileName': 'Beta', 'id': 2, 'lang': 'en',
      'ver': '1.0.0', 'libVer': '1.1.0', 'md5': '',
    },
    {'name': 'Evil', 'fileName': 'Evil', 'id': 3, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0', 'md5': ''},
    {'name': 'Polluter', 'fileName': 'Polluter', 'id': 4, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0', 'md5': ''},
    {'name': 'Hang', 'fileName': 'Hang', 'id': 5, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0', 'md5': ''},
    {'name': 'Fetch', 'fileName': 'Fetch', 'id': 6, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0', 'md5': ''},
    {'name': 'Hentai Tales', 'fileName': 'HentaiTales', 'id': 7, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0', 'md5': ''},
    {'name': 'Future', 'fileName': 'Future', 'id': 8, 'lang': 'en', 'ver': '1.0.0', 'libVer': '9.9.9', 'md5': ''},
    {'name': 'Broken', 'fileName': '../evil', 'id': 9, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0'},
    {'name': 'NoId', 'fileName': 'NoId', 'lang': 'en'},
    'junk',
  ],
  'styles': [],
  'js': [],
};

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ({int status, String body, Map<String, String> headers}) Function(
    Uri url,
    RequestOptions options,
  )
  handler;
  final List<Uri> requests = [];
  final List<RequestOptions> optionsLog = [];
  Future<ResponseBody> Function(RequestOptions options)? overrideFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    optionsLog.add(options);
    final override = overrideFetch;
    if (override != null) return override(options);
    final result = handler(options.uri, options);
    return ResponseBody.fromString(
      result.body,
      result.status,
      headers: {
        for (final e in result.headers.entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

({int status, String body, Map<String, String> headers}) _ok(String body) =>
    (status: 200, body: body, headers: const {});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('index parse', () {
    test('full shape: extra keys tolerated, broken entries skipped', () {
      final index = parseShosetsuIndex(
        jsonEncode(_indexJson()),
        repoBaseUrl: _repoBase,
      );
      expect(index.scripts.map((s) => s.id), ['1', '2', '3', '6', '8', '5', '7', '4']);
      expect(index.libraries.map((l) => l.name), ['ThemeLib', 'ExtLib']);
      final alpha = index.scripts.firstWhere((s) => s.id == '1');
      expect(alpha.imageUrl, '$_repoBase/icons/alpha.png');
      expect(alpha.md5, hasLength(64));
      expect(alpha.isNsfw, isFalse);
      final beta = index.scripts.firstWhere((s) => s.id == '2');
      expect(beta.md5, isEmpty);
      expect(beta.libVerSupported, isTrue);
      final future = index.scripts.firstWhere((s) => s.id == '8');
      expect(future.libVerSupported, isFalse);
      // Garbage or missing libVer is not "supported" by omission.
      expect(shosetsuLibVerSupported('v2.0.0'), isFalse);
      expect(shosetsuLibVerSupported(''), isFalse);
      expect(shosetsuLibVerSupported('1.1.0'), isTrue);
      final hentai = index.scripts.firstWhere((s) => s.id == '7');
      expect(hentai.isNsfw, isTrue);
    });

    test('not an object / scripts not a list is a format error', () {
      for (final body in ['[]', '"x"', '{"scripts":{}}', 'not json']) {
        expect(
          () => parseShosetsuIndex(body, repoBaseUrl: _repoBase),
          throwsA(isA<ShosetsuFormatException>()),
          reason: body,
        );
      }
      final empty = parseShosetsuIndex(
        '{"scripts":[]}',
        repoBaseUrl: _repoBase,
      );
      expect(empty.scripts, isEmpty);
    });

    test('duplicate id: higher version wins, same version keeps first', () {
      final index = parseShosetsuIndex(
        jsonEncode({
          'scripts': [
            {'name': 'First', 'fileName': 'A', 'id': 1, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0'},
            {'name': 'Same', 'fileName': 'A', 'id': 1, 'lang': 'en', 'ver': '1.0.0', 'libVer': '1.0.0'},
            {'name': 'Newer', 'fileName': 'A', 'id': 1, 'lang': 'en', 'ver': '1.2.0', 'libVer': '1.0.0'},
            {'name': 'Older', 'fileName': 'A', 'id': 1, 'lang': 'en', 'ver': '1.1.0', 'libVer': '1.0.0'},
          ],
        }),
        repoBaseUrl: _repoBase,
      );
      expect(index.scripts.single.name, 'Newer');
    });

    test('header parse: dep names, mismatch fields visible', () {
      final header = parseShosetsuHeader(_betaLua())!;
      expect(header.id, '2');
      expect(header.version, '1.0.0');
      expect(header.dep, ['ThemeLib']);
      expect(parseShosetsuHeader('return {}'), isNull);
      expect(parseShosetsuHeader('-- not json\nreturn {}'), isNull);
    });

    test('length operator rewrite: strings/comments untouched', () {
      expect(
        rewriteShosetsuLengthOperator('return #"abc" + 1'),
        'return __hutatsu_len("abc") + 1',
      );
      expect(
        rewriteShosetsuLengthOperator('local s = "#x" -- #y\nreturn #s'),
        'local s = "#x" -- #y\nreturn __hutatsu_len(s)',
      );
      expect(
        rewriteShosetsuLengthOperator('return #a.b[1]:c() .. "x"'),
        'return __hutatsu_len(a.b[1]:c()) .. "x"',
      );
      // ^ binds tighter than #: left as written, fails visibly.
      expect(rewriteShosetsuLengthOperator('return #t ^ 2'), 'return #t ^ 2');
    });

    test('repo url key: spellings key alike, hosts stay distinct', () {
      final key = shosetsuRepoUrlKey(_repoUrl);
      expect(shosetsuRepoUrlKey(_repoBase), key);
      expect(shosetsuRepoUrlKey('$_repoBase/index.json'), key);
      expect(
        shosetsuRepoUrlKey(
          'https://raw.githubusercontent.com/Owner/Repo/refs/heads/main/',
        ),
        shosetsuRepoUrlKey(
          'https://raw.githubusercontent.com/owner/repo/main',
        ),
      );
      expect(
        shosetsuRepoUrlKey('https://gitlab.com/shosetsuorg/extensions/-/raw/dev/'),
        isNot(shosetsuRepoUrlKey('https://repo.shosetsu.app/universe/')),
      );
      expect(shosetsuIndexUrl(_repoUrl), '$_repoBase/index.json');
      expect(
        resolveShosetsuScriptUrl(_repoBase, 'en', 'Alpha'),
        '$_repoBase/src/en/Alpha.lua',
      );
      expect(resolveShosetsuScriptUrl(_repoBase, 'en', '../evil'), isNull);
      expect(shosetsuLibraryUrlCandidates(_repoBase, '../evil'), isEmpty);
      expect(
        shosetsuLibraryUrlCandidates(_repoBase, 'ThemeLib'),
        ['$_repoBase/lib/ThemeLib.lua', '$_repoBase/lib/ThemeLib'],
      );
    });

    test('chapter html: sanitise, cap, plain text escape', () {
      final clean = sanitizeShosetsuChapterHtml(
        '<p onclick="x()">Hi<script>alert(1)</script>'
        '<a href="javascript:alert(1)">l</a></p>',
      );
      expect(clean, isNot(contains('script')));
      expect(clean, isNot(contains('onclick')));
      expect(clean, isNot(contains('javascript:')));
      expect(
        () => sanitizeShosetsuChapterHtml('x' * (kShosetsuChapterCap + 1)),
        throwsFormatException,
      );
      expect(kShosetsuChapterCap, 4 * 1024 * 1024);
      expect(
        shosetsuPlainTextToHtml('a <b>\n\nc'),
        '<p>a &lt;b&gt;</p>\n<p>c</p>',
      );
    });

    test('prefix sweep: novel mode + search tab from the start', () {
      const id = SourceId('shos:abc/1');
      expect(sourceIdMatchesContentMode(id, ContentMode.novel), isTrue);
      expect(sourceIdMatchesContentMode(id, ContentMode.anime), isFalse);
      expect(sourceIdMatchesContentMode(id, ContentMode.manga), isFalse);
      expect(ecosystemOf(id), SearchEcosystem.shosetsu);
      expect(
        ecosystemTabsFor([id]),
        contains(SearchEcosystem.shosetsu),
      );
      expect(ProfileSources.allNamespaces, contains('shosetsurepo'));
    });
  });

  group('manager + runtime', () {
    late Directory tempDir;
    late _FakeAdapter adapter;
    late ShosetsuManager manager;
    var nsfwAllowed = false;
    var indexOverride = _indexJson();
    var indexStatus = 200;
    final scriptOverrides = <String, String>{};

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('shosetsu_test');
      Hive.init(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      nsfwAllowed = false;
      indexOverride = _indexJson();
      indexStatus = 200;
      scriptOverrides.clear();
      adapter = _FakeAdapter((url, options) {
        if (url.path.endsWith('/index.json')) {
          return (
            status: indexStatus,
            body: jsonEncode(indexOverride),
            headers: const <String, String>{},
          );
        }
        if (url.path.contains('/src/en/')) {
          final name = url.pathSegments.last.replaceAll('.lua', '');
          final override = scriptOverrides[name];
          if (override != null) return _ok(override);
          return _ok(switch (name) {
            'Alpha' => _alphaLua(),
            'Beta' => _betaLua(),
            'Evil' => _evilLua(),
            'Polluter' => _polluterLua(),
            'Hang' => _hangLua(),
            'Fetch' => _fetchLua(),
            'HentaiTales' => _hentaiLua(),
            _ => 'return {}',
          });
        }
        if (url.path.endsWith('/lib/ThemeLib.lua')) return _ok(_themeLib);
        if (url.host == 'novels.example.test' && url.path == '/novel/one') {
          return _ok(
            '<html><body><h1>Novel One</h1>'
            '<img class="cover" src="/covers/one.jpg">'
            '<p class="desc">A fine novel.</p>'
            '<a class="chapter" href="/chapter/1">Chapter 1</a>'
            '<a class="chapter" href="/chapter/2">Chapter 2</a>'
            '</body></html>',
          );
        }
        if (url.host == 'novels.example.test' &&
            url.path.startsWith('/chapter/')) {
          return _ok(
            '<html><body><div class="content"><p>Text '
            '${url.path}</p><script>alert(1)</script></div>'
            '</body></html>',
          );
        }
        if (url.host == 'novels.example.test' && url.path == '/ok') {
          return _ok('ok');
        }
        if (url.host == 'a.example.test' && url.path == '/redir') {
          return (
            status: 302,
            body: '',
            headers: const {'location': 'https://b.example.test/echo'},
          );
        }
        if (url.host == 'a.example.test' && url.path == '/redir-private') {
          return (
            status: 302,
            body: '',
            headers: const {'location': 'https://127.0.0.1/admin'},
          );
        }
        if (url.host == 'a.example.test' && url.path == '/loop') {
          return (
            status: 302,
            body: '',
            headers: const {'location': 'https://a.example.test/loop'},
          );
        }
        if (url.host == 'a.example.test' && url.path == '/echo') {
          final auth = options.headers['Authorization'] ??
              options.headers['authorization'];
          return _ok(auth == null ? 'no-auth' : 'auth');
        }
        if (url.host == 'b.example.test') {
          final auth = options.headers['Authorization'] ??
              options.headers['authorization'];
          final keep =
              options.headers['X-Keep'] ?? options.headers['x-keep'];
          return _ok('${auth == null ? 'no-auth' : 'auth'}:$keep');
        }
        return (status: 404, body: 'nope', headers: const {});
      });
      manager = ShosetsuManager(
        dio: Dio()..httpClientAdapter = adapter,
        nsfwAllowed: () => nsfwAllowed,
      );
      await manager.init();
      if (Hive.isBoxOpen(ShosetsuManager.boxName)) {
        await Hive.box<dynamic>(ShosetsuManager.boxName).clear();
      }
    });

    tearDown(() {
      manager.dispose();
    });

    Future<ShosetsuRepo> addAndEnable(String scriptId) async {
      final repo = await manager.addRepo(_repoUrl);
      await manager.setExtensionEnabled(repo.key, scriptId, true);
      return repo;
    }

    ShosetsuProvider providerFor(String scriptId) {
      final active = manager.activeExtensions.firstWhere(
        (a) => a.script.id == scriptId,
      );
      return manager.get(SourceId(shosetsuSourceId(active.repo.tag, scriptId)))!;
    }

    test('add fetches index only: nothing on, no Lua downloaded', () async {
      final repo = await manager.addRepo(_repoUrl);
      expect(repo.scripts, hasLength(8));
      expect(manager.activeExtensions, isEmpty);
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.path, endsWith('/index.json'));
      // Re-adding a spelling variant does not duplicate or refetch.
      final again = await manager.addRepo('$_repoBase/index.json');
      expect(again.key, repo.key);
      expect(manager.repos, hasLength(1));
      expect(adapter.requests, hasLength(1));
    });

    test('add rejects non-public and empty repos', () async {
      await expectLater(
        manager.addRepo('http://repo.example.test/universe/'),
        throwsA(isA<ShosetsuInstallException>()),
      );
      await expectLater(
        manager.addRepo('https://127.0.0.1/universe/'),
        throwsA(isA<ShosetsuInstallException>()),
      );
      indexOverride = {'scripts': []};
      await expectLater(
        manager.addRepo(_repoUrl),
        throwsA(isA<ShosetsuInstallException>()),
      );
      expect(adapter.requests.where((u) => u.host == '127.0.0.1'), isEmpty);
    });

    test('enable downloads script, validates hash; listing/search/detail/text',
        () async {
      await addAndEnable('1');
      final provider = providerFor('1');
      expect(provider.sourceId, startsWith('shos:'));
      final popular = await provider.popular(page: 2);
      expect(popular.map((i) => i.title), ['Novel One p2', 'Novel Two']);
      expect(
        popular.first.cover.toString(),
        'https://novels.example.test/covers/one.jpg',
      );
      expect(popular.last.cover, isNull); // http cover dropped
      final home = await provider.getHome();
      expect(home!.single.title, 'Popular');
      expect(home.single.more!.kind, 'shos_popular');
      final search = await provider.search('moon', 3);
      expect(search.single.title, 'moon p3');
      final detail = await provider.getDetail(popular.first.url);
      expect(detail.title, 'Novel One');
      expect(detail.description, 'A fine novel.');
      expect(detail.studios, ['Author A', 'Author B']);
      expect(detail.genres, ['Fantasy', 'Action']);
      expect(detail.episodes.map((e) => e.title), ['Chapter 1', 'Chapter 2']);
      expect(detail.episodes.map((e) => e.number), [1.0, 2.0]);
      final text = await provider.getText(ChapterUrl(detail.episodes.first.url.toString()));
      expect(text.html, contains('Text /chapter/1'));
      expect(text.html, isNot(contains('script')));
      // Settings schema known after load.
      final repo = manager.repos.single;
      expect(
        manager.settingsSchemaFor(repo.key, '1')!.single['id'],
        'token',
      );
    });

    test('theme library Require + STRING chapter + no search', () async {
      await addAndEnable('2');
      expect(
        adapter.requests.any((u) => u.path.endsWith('/lib/ThemeLib.lua')),
        isTrue,
      );
      final provider = providerFor('2');
      final popular = await provider.popular();
      expect(popular.single.title, 'Beta Novel');
      expect(await provider.search('x', 1), isEmpty);
      final detail = await provider.getDetail(popular.single.url);
      expect(detail.studios, ['Solo Author']);
      expect(detail.genres, ['Drama', 'Romance']);
      final text = await provider.getText(ChapterUrl(detail.episodes.first.url.toString()));
      expect(text.html, contains('First &lt;b&gt;line&lt;/b&gt; &amp; more'));
      expect(text.html, contains('<p>Second paragraph</p>'));
    });

    test('sandbox escape probe: host surface closed, fetch strict', () async {
      await addAndEnable('3');
      final provider = providerFor('3');
      final items = await provider.popular();
      final f = jsonDecode(items.single.title) as Map<String, dynamic>;
      expect(f['io'], 'nil');
      expect(f['osExecute'], 'nil');
      expect(f['osGetenv'], 'nil');
      expect(f['osClock'], 'function');
      expect(f['package'], 'nil');
      expect(f['debug'], 'nil');
      expect(f['require'], 'nil');
      expect(f['load'], 'nil');
      expect(f['loadfile'], 'nil');
      expect(f['dofile'], 'nil');
      expect(f['stringDump'], 'nil');
      expect(f['frozenLib'], isFalse);
      expect(f['newGlobal'], isFalse);
      expect(f['metatable'], 'frozen');
      expect(f['loopback'], isFalse);
      expect(f['http'], isFalse);
      expect(f['publicGet'], 200);
      expect(
        adapter.requests.where((u) => u.host == '127.0.0.1'),
        isEmpty,
      );
      expect(f['repCap'], isFalse);
      expect(f['docSize'], 2);
      expect(f['docFirst'], 'One');
      expect(f['docGet'], '2');
      expect(f['docEach'], ['One', 'Two']);
      expect(f['docContains'], 'Hello World');
      expect(f['docHtml'], contains('<b>World</b>'));
      expect(f['b64'], 'hello');
    });

    test('isolation: polluter cannot touch alpha engine', () async {
      await addAndEnable('4');
      final repo = manager.repos.single;
      await manager.setExtensionEnabled(repo.key, '1', true);
      final polluter = providerFor('4');
      final items = await polluter.popular();
      expect(items.single.title, 'pollute false nil');
      final alpha = providerFor('1');
      expect((await alpha.popular()).first.title, 'Novel One p1');
    });

    Future<Map<String, dynamic>> probeFields() async {
      scriptOverrides['Beta'] = _probeLua();
      await addAndEnable('2');
      final items = await providerFor('2').popular();
      return jsonDecode(items.single.title) as Map<String, dynamic>;
    }

    test('review MEDIUM-1: rep separator, format width, concat capped',
        () async {
      final f = await probeFields();
      // The reviewer's bypass: 200,010,000 chars before the fix.
      expect(f['repSep'], isFalse);
      expect(f['repOk'], 'ab-ab-ab');
      expect(f['formatWidth'], isFalse);
      expect(f['formatOk'], '00042');
      expect(f['concatCap'], isFalse);
      expect(f['concatOk'], 'a-b');
    });

    test(
        'review MEDIUM-1 remainder: metamethod-aware format/concat '
        'caps, gsub capped', () async {
      scriptOverrides['Beta'] = _capProbeLua();
      await addAndEnable('2');
      final items = await providerFor('2').popular();
      final f =
          jsonDecode(items.single.title) as Map<String, dynamic>;
      // The re-reviewer's bypasses: 20,000,000 and 40,000,000
      // chars before the fix.
      expect(f['concatMeta'], isFalse);
      expect(f['concatMetaOk'], 'v1-v2-v3');
      expect(f['concatGrowing'], isFalse);
      expect(f['concatRange'], '20,30');
      expect(f['concatInvalid'], isFalse);
      expect(f['formatMeta'], isFalse);
      expect(f['formatMetaOk'], 'hi!');
      expect(f['formatGrowing'], isFalse);
      expect(f['formatShift'], isFalse);
      expect(f['formatBoolNil'], 'true/nil/42');
      expect(f['formatPrecMeta'], 'zzz');
      expect(f['gsubCap'], isFalse);
      expect(f['gsubOk'], 'hell0 w0rld/2');
      expect(f['gsubLimit'], 'bba/2');
      // The interpreter does not support function/table gsub
      // replacements at all: visible failure, never expansion.
      expect(f['gsubFn'], isFalse);
      expect(f['gsubTable'], isFalse);
    });

    test(
        'review MEDIUM remainder: missing format argument errors, '
        'missing-argument class audited', () async {
      scriptOverrides['Beta'] = _missingArgProbeLua();
      await addAndEnable('2');
      final items = await providerFor('2').popular();
      final f =
          jsonDecode(items.single.title) as Map<String, dynamic>;
      // 73 checks, each one flag character: the reviewer's
      // 6-tags/4-evil and 10-tags/1-evil format probes, plain
      // and numeric missing arguments, width/precision and
      // method-syntax variants, explicit-nil/%%/extra-arg
      // behaviour, no __tostring side effect on refusal, and
      // missing required arguments (with optional defaults
      // intact) across rep/gsub/concat, string.*, table.*,
      // the basic library, math/os/coroutine, and our own
      // json/base64/GET/Document/Require/rawset/xpcall and
      // Element methods. Before the fix the first checks
      // produced 24,000,000 / 40,000,000 characters instead
      // of erroring.
      expect(f['flags'], '1' * 73);
    });

    test(
        'review MEDIUM remainder: positional sprintf segments '
        'cannot pass the format cap', () async {
      scriptOverrides['Beta'] = _formatProbeLua();
      await addAndEnable('2');
      final items = await providerFor('2').popular();
      final f =
          jsonDecode(items.single.title) as Map<String, dynamic>;
      // 36 checks, each one flag character: the reviewer's
      // three positional probes (was 20,000,000 / 20,000,000
      // / 24,000,000 characters), positional variants and
      // method syntax, other unsupported segments failing
      // visibly, refusal with zero __tostring side effects,
      // cap exactness at 16,000,000, and the ordinary format
      // subset with exact output. string.format is a Dart
      // formatter now (shosetsu_format.dart); there is no
      // delegate segment left to reinterpret.
      expect(f['flags'], '1' * 36);
    });

    test('review MEDIUM-2: freeze holds vs overwrite, rawset, table.*',
        () async {
      final f = await probeFields();
      expect(f['overwriteFormat'], isFalse);
      expect(f['formatAfter'], '7');
      expect(f['overwriteGet'], isFalse);
      expect(f['rawsetGlobal'], isFalse);
      expect(f['rawsetLib'], isFalse);
      expect(f['rawsetExisting'], isFalse);
      expect(f['tableInsert'], isFalse);
      expect(f['setmt'], isFalse);
      expect(f['stringMt'], 'frozen');
      expect(f['upper'], 'ABC');
      expect(f['pairsCount'], greaterThan(10));
      expect(f['novel'], 'T');
      // Require-loaded library inherits the clean host.
      expect(f['themeName'], 'Beta');
      // Ordinary tables are untouched by the guards.
      expect(f['rawsetNormal'], 1);
      expect(f['sortInsert'], '1,2,3,4');
    });

    test('review MEDIUM-4: # works on strings and tables in expressions',
        () async {
      final f = await probeFields();
      expect(f['lenStr'], 3);
      expect(f['lenExpr'], 4);
      expect(f['lenTable'], 2);
      expect(f['lenSub'], 'hell');
      expect(f['lenConcat'], 'n=4');
      expect(f['lenAppend'], 2);
    });

    test('review LOW: error message carries no URL or query', () async {
      scriptOverrides['Beta'] = _probeLua();
      await addAndEnable('2');
      final provider = providerFor('2');
      final ref = WebUrl(
        'shos://ref?v=1&k=chapter&id=${Uri.encodeQueryComponent('/chapter/1')}',
      );
      await expectLater(
        provider.getText(ChapterUrl(ref.toString())),
        throwsA(
          predicate<Object>(
            (e) =>
                !e.toString().contains('SECRETQUERY') &&
                !e.toString().contains('novels.example.test'),
          ),
        ),
      );
    });

    test('review LOW: header without id/ver/libVer refuses enable',
        () async {
      // Index and header both omit ver, so only the
      // completeness check (not a mismatch) can refuse this.
      indexOverride = _indexJson();
      for (final script in indexOverride['scripts'] as List) {
        if (script is Map && script['id'] == 2) script['ver'] = '';
      }
      scriptOverrides['Beta'] =
          '-- {"id":2,"libVer":"1.1.0","dep":["ThemeLib"]}\n'
          '${_betaLua().split('\n').skip(1).join('\n')}';
      final repo = await manager.addRepo(_repoUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, '2', true),
        throwsA(isA<ShosetsuInstallException>()),
      );
      expect(manager.activeExtensions, isEmpty);
    });

    test('fetch: sensitive headers stripped cross-host, kept same-host, '
        'redirects revalidated, status returned', () async {
      await addAndEnable('6');
      final provider = providerFor('6');
      final items = await provider.popular();
      // redir cross-host: no-auth + X-Keep kept; echo same-host:
      // auth kept; private redirect blocked; loop blocked; 404
      // status handed to the extension.
      expect(items.single.title, 'no-auth:yes|auth|false|false|404');
    });

    test('hang: timeout kills worker, other extension still works',
        () async {
      await addAndEnable('5');
      final repo = manager.repos.single;
      await manager.setExtensionEnabled(repo.key, '1', true);
      final hang = providerFor('5');
      // popular() swallows into empty; callExtension surfaces it.
      final active = manager.activeExtensions.firstWhere(
        (a) => a.script.id == '5',
      );
      await expectLater(
        manager.callExtension(
          active.repo,
          active.script,
          'listing',
          [0, 1],
          timeout: const Duration(seconds: 2),
        ),
        throwsA(anything),
      );
      expect(hang, isNotNull);
      final alpha = providerFor('1');
      expect((await alpha.popular()).first.title, 'Novel One p1');
    });

    test('nsfw signal gated at enable and listing; libVer refused',
        () async {
      final repo = await manager.addRepo(_repoUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, '7', true),
        throwsA(isA<ShosetsuInstallException>()),
      );
      await expectLater(
        manager.setExtensionEnabled(repo.key, '8', true),
        throwsA(isA<ShosetsuInstallException>()),
      );
      expect(manager.activeExtensions, isEmpty);
      nsfwAllowed = true;
      await manager.setExtensionEnabled(repo.key, '7', true);
      expect(manager.activeExtensions.single.script.id, '7');
    });

    test('header mismatch and hash mismatch refuse enable', () async {
      // Beta carries no declared hash, so only the header
      // identity check can refuse this enable.
      scriptOverrides['Beta'] = _betaLua().replaceFirst(
        '"id":2',
        '"id":99',
      );
      final repo = await manager.addRepo(_repoUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, '2', true),
        throwsA(isA<ShosetsuInstallException>()),
      );
      scriptOverrides['Alpha'] = '${_alphaLua()}\n-- tampered';
      await expectLater(
        manager.setExtensionEnabled(repo.key, '1', true),
        throwsA(isA<ShosetsuInstallException>()),
      );
      expect(manager.activeExtensions, isEmpty);
    });

    test('disable/master-off: stale provider answers empty', () async {
      final repo = await addAndEnable('1');
      final provider = providerFor('1');
      expect(await provider.popular(), isNotEmpty);
      await manager.setExtensionEnabled(repo.key, '1', false);
      expect(await provider.popular(), isEmpty);
      expect(manager.get(provider.sourceId), isNull);
      await manager.setExtensionEnabled(repo.key, '1', true);
      await manager.setMasterEnabled(false);
      expect(manager.activeExtensions, isEmpty);
      expect(await provider.popular(), isEmpty);
    });

    test('getPassage failure throws, empty stays empty', () async {
      await addAndEnable('1');
      final provider = providerFor('1');
      final boom = WebUrl(
        'shos://ref?v=1&k=chapter&id=${Uri.encodeQueryComponent('/chapter/boom')}',
      );
      await expectLater(
        provider.getText(ChapterUrl(boom.toString())),
        throwsA(anything),
      );
      final empty = WebUrl(
        'shos://ref?v=1&k=chapter&id=${Uri.encodeQueryComponent('/chapter/empty')}',
      );
      final text = await provider.getText(ChapterUrl(empty.toString()));
      expect(text.html, isEmpty);
    });

    test('backup carries url+enabled only, restore re-downloads', () async {
      final repo = await addAndEnable('1');
      await manager.setSettingValues(repo.key, '1', {'token': 'SECRET-VALUE'});
      final entries = manager.backupEntries();
      final encoded = jsonEncode(entries);
      expect(encoded, contains(_repoBase));
      expect(encoded, isNot(contains('SECRET-VALUE')));
      expect(encoded, isNot(contains('Novel One')));
      expect(entries.single['enabledExtensions'], ['1']);
      // Wipe and restore.
      await manager.removeRepo(repo.key);
      expect(manager.repos, isEmpty);
      final before = adapter.requests.length;
      final failures = await manager.restoreBackupEntries(entries);
      expect(failures, isEmpty);
      expect(manager.activeExtensions.single.script.id, '1');
      expect(adapter.requests.length, greaterThan(before));
    });

    test('refresh: version change drops code, stale keeps state', () async {
      final repo = await addAndEnable('1');
      expect(await providerFor('1').popular(), isNotEmpty);
      indexOverride = _indexJson();
      (indexOverride['scripts'] as List)[0] = {
        'name': 'Alpha', 'fileName': 'Alpha', 'id': 1, 'lang': 'en',
        'ver': '1.0.1', 'libVer': '1.0.0', 'md5': '',
      };
      scriptOverrides['Alpha'] = _alphaLua().replaceFirst(
        '"ver":"1.0.0"',
        '"ver":"1.0.1"',
      );
      final changed = await manager.refreshRepo(repo.key);
      expect(changed, 1);
      // Code was dropped; next call re-downloads the new version.
      final before = adapter.requests.length;
      expect(await providerFor('1').popular(), isNotEmpty);
      expect(
        adapter.requests.skip(before).any(
          (u) => u.path.contains('/src/en/Alpha.lua'),
        ),
        isTrue,
      );
    });


    test('index 429 is not retried', () async {
      indexStatus = 429;
      await expectLater(
        manager.addRepo(_repoUrl),
        throwsA(isA<ShosetsuInstallException>()),
      );
      expect(adapter.requests, hasLength(1));
    });

    test('Require traversal and missing library fail visibly', () async {
      scriptOverrides['Beta'] = _betaLua().replaceFirst(
        'Require("ThemeLib")',
        'Require("../evil")',
      );
      final repo = await manager.addRepo(_repoUrl);
      await manager.setExtensionEnabled(repo.key, '2', true);
      final active = manager.activeExtensions.single;
      await expectLater(
        manager.callExtension(active.repo, active.script, 'listing', [0, 1]),
        throwsA(anything),
      );
      expect(
        adapter.requests.any((u) => u.path.contains('evil')),
        isFalse,
      );
    });

    test('two repos with same script id stay distinct sources', () async {
      final repo = await addAndEnable('1');
      final other = await manager.addRepo(
        'https://other.example.test/universe/',
      );
      await manager.setExtensionEnabled(other.key, '1', true);
      final ids = manager.installedSources.map((s) => s.id).toSet();
      expect(ids, hasLength(2));
      expect(repo.tag, isNot(other.tag));
    });

    test('profile claim: no fetch, no inherited switches or settings',
        () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = ShosetsuManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        nsfwAllowed: () => nsfwAllowed,
      );
      addTearDown(profiled.dispose);
      await profiled.init();
      final repo = await profiled.addRepo(_repoUrl);
      await profiled.setExtensionEnabled(repo.key, '1', true);
      await profiled.setSettingValues(repo.key, '1', {'token': 'A-SECRET'});
      expect(profiled.activeExtensions, hasLength(1));
      final before = adapter.requests.length;
      active = 'b';
      expect(profiled.repos, isEmpty);
      final claimed = await profiled.addRepo(_repoUrl);
      expect(adapter.requests.length, before);
      expect(claimed.key, repo.key);
      expect(profiled.activeExtensions, isEmpty);
      expect(profiled.settingValuesFor(repo.key, '1'), isEmpty);
      expect(jsonEncode(profiled.backupEntries()), isNot(contains('A-SECRET')));
    });

    test('settings values bake into engine per profile', () async {
      final repo = await addAndEnable('1');
      await manager.setSettingValues(repo.key, '1', {'token': 'tok-1'});
      expect(manager.settingValuesFor(repo.key, '1')['token'], 'tok-1');
      expect(await providerFor('1').popular(), isNotEmpty);
    });

    test('index cache: TTL hit fetches nothing, validator protects cache',
        () async {
      await Hive.openBox<dynamic>('shosetsu_index_cache_test');
      await Hive.box<dynamic>('shosetsu_index_cache_test').clear();
      final cache = IndexCache(boxName: 'shosetsu_index_cache_test');
      final cached = ShosetsuManager(
        dio: Dio()..httpClientAdapter = adapter,
        indexCache: cache,
        indexFetcher: dioIndexFetcher(
          dio: Dio()..httpClientAdapter = adapter,
          publicHttpsOnly: true,
          extra: const {
            'hutatsu.shosetsuExtension': true,
            'hutatsu.indexCache': true,
          },
          timeout: const Duration(seconds: 5),
          maxBytes: ShosetsuManager.maxIndexBytes,
        ),
        nsfwAllowed: () => nsfwAllowed,
      );
      addTearDown(cached.dispose);
      await cached.init();
      final repo = await cached.addRepo(_repoUrl);
      final afterAdd = adapter.requests.length;
      // Background refresh inside TTL: no fetch.
      expect(
        await cached.refreshRepo(repo.key, force: false, background: true),
        0,
      );
      expect(adapter.requests.length, afterAdd);
      // Broken index must not replace the good cache/state.
      indexOverride = {'scripts': 'broken'};
      await expectLater(
        cached.refreshRepo(repo.key),
        throwsA(isA<ShosetsuInstallException>()),
      );
      expect(cached.repos.single.scripts, hasLength(8));
    });
  });
}
