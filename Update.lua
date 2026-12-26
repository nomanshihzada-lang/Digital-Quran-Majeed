require "import"
import "android.widget.*"
import "android.view.*"
import "android.app.*"
import "android.media.*"
import "android.content.*"
import "android.os.*"
import "android.graphics.Typeface"
import "android.graphics.Color"
import "android.net.Uri"
import "java.io.File"
import "java.io.FileOutputStream"
import "java.lang.Runnable"
import "java.lang.Thread"
import "java.net.URL"
import "java.net.URLEncoder"
import "java.io.BufferedReader"
import "java.io.InputStreamReader"
import "android.text.TextWatcher"
import "android.speech.RecognizerIntent"
import "java.util.Calendar"
import "java.util.TimeZone"
-- v3.2.8 HOME-FIRST STARTUP (kept in v3.2.9): pehle loading/Home screen dikhao, phir
-- baaki saara setup handler ke zariye chalao. Pehle poori 248KB file
-- execute hoti thi, phir aakhir mein Home banta tha, aur saath prayer/
-- reciters/whats-new/data-refresh network threads Lua lock pakad kar
-- UI aur TalkBack ko 20-30 second tak roke rakhte thay.
local _v326Handler = nil
local _v326T0 = 0
pcall(function()
if activity == nil and this ~= nil then activity = this end
_v326Handler = Handler(Looper.getMainLooper())
pcall(function() _v326T0 = luajava.bindClass("java.lang.System").currentTimeMillis() end)
activity.setContentView(loadlayout{
LinearLayout, orientation=1, layout_width=-1, layout_height=-1, gravity="center", padding="24dp", backgroundColor="#FFFFFF",
{TextView, text="Quran Majeed v3.2.9", textSize="26sp", typeface=Typeface.DEFAULT_BOLD, gravity="center", textColor="#1B5E20", contentDescription="Quran Majeed, version 3.2.9"},
{TextView, text="Loading, please wait", textSize="16sp", gravity="center", layout_marginTop="12dp", textColor="#000000", contentDescription="Loading, please wait"}
})
end)
local function V25_mainInit()
local mp = nil
local screen = "home"
local currentIndex = 1
local currentReciter = 1
local autoNextMode = true
local isPaused = false
local PS = {speed=1.0, ayahRepeat=1, surahRepeat=1, surahRepeatRem=0, externalPlayback=false, externalPreparing=false, externalPausePending=false, externalUrl=nil, externalPath=nil, externalLabel=nil, notifActionErrorShown=false}
V25 = V25 or { items = {}, files = {}, modes = {}, qariItems = {}, qariFiles = {} }
function savePlaybackSpeed(v)
PS.speed = v
pcall(function()
if activity then
activity.getSharedPreferences("QuranAppPrefs", 0).edit().putFloat("playbackSpeed", v).apply()
end
end)
end
function applyPlaybackSpeed(player)
if not player then return end
pcall(function()
if Build.VERSION.SDK_INT >= 23 then
player.setPlaybackParams(player.getPlaybackParams().setSpeed(PS.speed))
end
end)
end
local sleepTimerMinutes = 0
local seekSeconds = 10
local targetSleepTime = 0
local handler = Handler(Looper.getMainLooper())
local updateTask = nil
local publicDownloadsRoot = Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS).getAbsolutePath()
local downloadDir = publicDownloadsRoot .. "/Quran_Files/"
local duaAudioDir = publicDownloadsRoot .. "/Dua_Audio/"
local bookAudioDir = publicDownloadsRoot .. "/Islam_Books/"
local paraAudioDir = publicDownloadsRoot .. "/Para_Audio/"
local azanAudioDir = publicDownloadsRoot .. "/Azan_Audio/"
local listeningAudioDir = publicDownloadsRoot .. "/Listening_Audio/"
V27 = {cats={{"tilawat-radio","Tilawat Radio - Live Makkah and Madinah",4},{"seerat","Seerat Audio",29},{"sahaba-stories","Sahaba Stories",21},{"kids-stories","Kids Stories",20},{"durood-azkar","Durood and Azkar",5},{"tafseer-more","More Tafseer - Ibn Kathir Urdu",115},{"hamd","Hamd Collection",120},{"manqabat","Manqabat Collection",36},{"ramzan-bayanat","Ramzan Special Bayanat",31},{"muharram-karbala","Muharram and Karbala Bayanat",20},{"women-bayanat","Women Bayanat",150},{"islamic-quiz","Islamic Quiz - Zehni Azmaish",158},{"daily-dua","Daily Dua Audio",3},{"friday-khutba","Friday Khutba Audio",3},{"qawwali","Qawwali Collection",32},{"sufi-kalam","Sufi Kalam",27},{"kids-songs","Islamic Songs for Kids",73},{"azaan","Azaan Collection",90},{"special-surahs","Special Surahs - Yaseen Kahf Mulk",12},{"ruqyah","Ruqyah Audio",22},{"istikhara-dua","Istikhara Dua",2}}, resumePosMs=0, tick=0}
local duaMp = nil
local appColorStr = "#1B5E20"
local M = {}
local BDIT = "Islamic Duain - Masnoon Duain (Audio)"
M.getThemeColors = function() return "#FFFFFF", "#000000" end
M.applyWallpaper = function(view, bgColor) if view then view.setBackgroundColor(Color.parseColor(bgColor)) end end
local function tr(text) return text end

-- ===== v3.2.4 data files: bari lists ab alag TXT files mein hain (GitHub data/ folder) =====
-- Pehli dafa internet se download hokar phone par cache ho jati hain
-- (Downloads/QuranMajeedData/). Us ke baad offline bhi cache se chalti hain.
-- Agar pehli dafa internet na ho aur cache bhi na ho, to woh list khaali rahegi
-- aur internet aane par dobara kholne se load ho jayegi. Jhoota dawa nahi.
V25.DATA_BASE = "https://raw.githubusercontent.com/nomanshihzada-lang/Digital-Quran-Majeed/main/data/"
V25.dataCacheDir = publicDownloadsRoot .. "/QuranMajeedData-v323b/"
V25.oldDataCacheDir = publicDownloadsRoot .. "/QuranMajeedData/"
V25._dataStale = false
local function ensureQuranDirs()
for _, d in ipairs({downloadDir, duaAudioDir, bookAudioDir, paraAudioDir, azanAudioDir, V25.dataCacheDir}) do
pcall(function() if not File(d).exists() then File(d).mkdirs() end end)
end
end
V25._dataCache = {}
function V25.loadData(name)
if V25._dataCache[name] ~= nil then return V25._dataCache[name] end
local function tryLoad(txt)
if not txt or txt == "" then return nil end
local fn = (loadstring or load)(txt)
if not fn then return nil end
local ok, res = pcall(fn)
if ok then return res end
return nil
end
local cachePath = V25.dataCacheDir .. name
local result = nil
pcall(function()
local f = io.open(cachePath, "r")
if f then local txt = f:read("*a") f:close() result = tryLoad(txt) end
end)
if result == nil then
-- v3.2.4 crash fix: purani cache (v3.2.2) se foran kholo, network par
-- main thread ko mat roko. Nayi files ek hi background thread mein
-- ahista ahista aa jayengi, agli dafa wohi chalengi.
pcall(function()
local f = io.open(V25.oldDataCacheDir .. name, "r")
if f then local txt = f:read("*a") f:close() result = tryLoad(txt) end
end)
if result ~= nil then V25._dataStale = true end
end
-- v3.2.5/3.2.8 speed fix: cache miss par main thread par synchronous network
-- download NAHI hoga. Pehle har missing file par 8-15 second tak tool
-- ruka rehta tha, yahi open-time lag ki sab se bari wajah thi. Ab list
-- khaali wapas aati hai aur ek hi background thread (refreshDataBackground)
-- file download karke cache mein rakh deta hai; agli dafa wohi chalegi.
if result ~= nil then V25._dataCache[name] = result end
return result
end
function V25.loadBooks()
if V25.BOOKS and #V25.BOOKS > 0 then return V25.BOOKS end
local all = {}
for _, name in ipairs({"books.txt", "naats.txt", "bayanat.txt"}) do
local part = V25.loadData(name)
if type(part) == "table" then for _, b in ipairs(part) do all[#all + 1] = b end end
end
V25.BOOKS = all
return all
end
-- v3.2.4 crash fix: v3.2.3 mein 12 parallel background threads thay aur
-- saath main thread bhi wohi files download kar raha tha. Jieshuo/AndroLua
-- ka Lua ek hi waqt mein itne threads ke liye safe nahi, is liye tool
-- "not responding" ho kar band ho jata tha. Ab sirf EK background thread,
-- ek ek file, home khulne ke baad. Koi parallel thread nahi.
function V25.refreshDataBackground()
if V25._refreshStarted then return end
V25._refreshStarted = true
pcall(function()
Thread(Runnable{run=function()
pcall(function() Thread.currentThread():setPriority(Thread.MIN_PRIORITY) end)
local names = {"surahs-paras.txt","reciters.txt","reciters-surah.txt","tools.txt","names-ayahs.txt","duas.txt","hadith.txt","israr-tafseer.txt","translations.txt","books.txt","naats.txt","bayanat.txt","listening-tilawat-radio.txt","listening-seerat.txt","listening-sahaba-stories.txt","listening-kids-stories.txt","listening-durood-azkar.txt","listening-tafseer-more.txt","listening-hamd.txt","listening-manqabat.txt","listening-ramzan-bayanat.txt","listening-muharram-karbala.txt","listening-women-bayanat.txt","listening-islamic-quiz.txt","listening-daily-dua.txt","listening-friday-khutba.txt","listening-qawwali.txt","listening-sufi-kalam.txt","listening-kids-songs.txt","listening-azaan.txt","listening-special-surahs.txt","listening-ruqyah.txt","listening-istikhara-dua.txt"}
for _, n in ipairs(names) do
local cachePath = V25.dataCacheDir .. n
-- v3.2.9 hang fix: background thread mein Lua code EXECUTE nahi hoga.
-- Pehle yahan har cached file (kul 1.15 MB, 33 files) loadstring+pcall se
-- background thread mein chalti thi. AndroLua ka Lua state ek hi hai, is
-- liye woh thread main/UI thread ko rok kar "not responding" kar deta tha,
-- khaas taur par jab Listening Library click par ye refresh shuru hota tha.
-- Ab sirf file exists + size check hai. Asli parse sirf main thread par,
-- ek file, jab woh screen khule.
local _need = true
pcall(function() local _cf = File(cachePath) if _cf.exists() and _cf.length() > 100 then _need = false end end)
if _need then
pcall(function()
local conn = URL(V25.DATA_BASE .. n).openConnection()
conn.setConnectTimeout(5000) conn.setReadTimeout(10000)
local reader = BufferedReader(InputStreamReader(conn.getInputStream(), "UTF-8"))
local parts = {} local line = reader.readLine()
while line ~= nil do parts[#parts + 1] = line line = reader.readLine() end
reader.close()
local txt = table.concat(parts, "\n")
-- v3.2.9: download ki validation bhi Lua execute kiye baghair (sirf
-- "return" check). Kharab file screen khulne par loadData mein pakri
-- jayegi aur wahan se dobara download hogi.
local _valid = (#txt > 100) and (txt:find("return", 1, true) ~= nil)
if txt ~= "" and _valid then
local tmpPath = cachePath .. ".bg.tmp"
local f = io.open(tmpPath, "w")
if f then f:write(txt) f:close() File(tmpPath).renameTo(File(cachePath)) end
end
end)
end
pcall(function() Thread.sleep(400) end)
end
end}).start()
end)
end

pcall(function()
if activity == nil and this ~= nil then activity = this end
end)
local prefs = nil
pcall(function()
prefs = activity.getSharedPreferences("QuranAppPrefs", 0)
end)
if not prefs then
error("Activity context nahi mila.\n\nAndroLua Pro mein project bana kar Run karein.\nJieshuo → Tools folder se seedha main.lua load mat karein — wahan Activity inject nahi hoti.\n\nSahi tareeqa: AndroLua Pro → New Project → is file ko main.lua banao → Run.")
end
pcall(function()
local s = prefs.getFloat("playbackSpeed", 1.0)
if s and s > 0 then PS.speed = s end
end)
pcall(function() sleepTimerMinutes = prefs.getInt("sleepTimerMinutes", 0) end)
if type(sleepTimerMinutes) ~= "number" then sleepTimerMinutes = 0 end
local completedSurahsStr = prefs.getString("completedSurahs", "")
local completedSurahs = {}
if completedSurahsStr ~= "" then for s in string.gmatch(completedSurahsStr, "([^,]+)") do completedSurahs[tonumber(s)] = true end end
M.saveCompletedSurahs = function()
local arr = {}
for k,v in pairs(completedSurahs) do if v then table.insert(arr, k) end end
prefs.edit().putString("completedSurahs", table.concat(arr, ",")).apply()
end
M.loadPairMap = function(key)
local s = prefs.getString(key, "")
local map = {}
if s ~= "" then
for pair in string.gmatch(s, "([^,]+)") do
local a, b = pair:match("^(%d+):(%d+)$")
if a then map[tonumber(a)] = tonumber(b) end
end
end
return map
end
M.savePairMap = function(key, map)
local parts = {}
for k, v in pairs(map) do table.insert(parts, k .. ":" .. v) end
prefs.edit().putString(key, table.concat(parts, ",")).apply()
end
local lastAyahProgress = M.loadPairMap("lastAyahProgress")
M.saveLastAyahProgress = function(surahIdx, ayahNum)
lastAyahProgress[surahIdx] = ayahNum
M.savePairMap("lastAyahProgress", lastAyahProgress)
end
local lastRukuProgress = M.loadPairMap("lastRukuProgress")
M.saveLastRukuProgress = function(surahIdx, rukuIdx)
lastRukuProgress[surahIdx] = rukuIdx
M.savePairMap("lastRukuProgress", lastRukuProgress)
end
local tasbeehCount = prefs.getInt("activeCount", 0)
local tasbeehTarget = prefs.getInt("activeTarget", 33)
local currentWazeefaIndex = prefs.getInt("activeWazeefa", 0)
local tasbeehBeepEnabled = prefs.getBoolean("tasbeehBeep", true)
local tasbeehVibrateEnabled = prefs.getBoolean("tasbeehVibrate", true)
local lifetimeZikrTotal = prefs.getInt("lifetimeZikrTotal", 0)
local lastPlayedSurah = prefs.getInt("lastSurah", 1)
local readingFontSize = prefs.getInt("readingFontSize", 22)
PS.ayahRepeat = prefs.getInt("ayahRepeatCount", 1)
PS.surahRepeat = prefs.getInt("surahRepeatCount", 1)
PS.surahRepeatRem = 0
function saveAyahRepeatCount(v)
PS.ayahRepeat = v
prefs.edit().putInt("ayahRepeatCount", v).apply()
end
function saveSurahRepeatCount(v)
PS.surahRepeat = v
prefs.edit().putInt("surahRepeatCount", v).apply()
end
local savedCity = prefs.getString("userCity", "Abbottabad")
local savedCountry = prefs.getString("userCountry", "Pakistan")
local prayerFajr = prefs.getString("pFajr", "04:10")
local prayerDhuhr = prefs.getString("pDhuhr", "12:15")
local prayerAsr = prefs.getString("pAsr", "16:45")
local prayerMaghrib = prefs.getString("pMaghrib", "19:10")
local prayerIsha = prefs.getString("pIsha", "20:30")
local prayerSunrise = prefs.getString("pSunrise", "06:15")
V25.HIJRI_OFFSET_DAYS = 0
function V25.getHijriOffset() return V25.HIJRI_OFFSET_DAYS end
pcall(function() prefs.edit().remove("hijriDayOffset").remove("hijriOffsetManual").remove("hijriDate").apply() end)
V25.hijriDayOffset = 0
local savedPrayerTimezone = prefs.getString("prayerTimeZone", "Asia/Karachi")
local function slug(s)
local out = tostring(s):gsub("%s+", "_"):gsub("[^%w_]", "")
if out == "" then out = "reciter" end
return out
end
function ft(ms)
ms=tonumber(ms) or 0
local sec=math.max(0,math.floor(ms/1000))
return string.format("%02d:%02d",math.floor(sec/60),sec%60)
end
local function to12Hour(t)
local h, m = t:match("(%d+):(%d+)")
if not h then return t end
h = tonumber(h)
local suffix = (h < 12) and "AM" or "PM"
local h12 = h % 12
if h12 == 0 then h12 = 12 end
return h12 .. ":" .. m .. " " .. suffix
end
M.getPunjabiDate = function()
local punjabiMonths = {"Chet","Vaisakh","Jeth","Harh","Sawan","Bhadon","Asu","Katik","Maghar","Poh","Magh","Phagun"}
local starts = {{3,14},{4,14},{5,15},{6,15},{7,16},{8,16},{9,15},{10,15},{11,14},{12,14},{1,13},{2,12}}
local now = os.date("*t")
local y, m, d = now.year, now.month, now.day
local winStartYear = y
if (m < 3) or (m == 3 and d < 14) then winStartYear = y - 1 end
local boundaries = {}
for i = 1, 12 do
local mm, dd = starts[i][1], starts[i][2]
local yy = (mm < 3) and (winStartYear + 1) or winStartYear
boundaries[i] = os.time({year=yy, month=mm, day=dd, hour=0})
end
local nextWindowStart = os.time({year=winStartYear+1, month=3, day=14, hour=0})
local today = os.time({year=y, month=m, day=d, hour=0})
local monthIdx = 12
for i = 1, 12 do
local upperBound = (i < 12) and boundaries[i+1] or nextWindowStart
if today >= boundaries[i] and today < upperBound then monthIdx = i break end
end
local dayOfMonth = math.floor((today - boundaries[monthIdx]) / 86400) + 1
local nsYear = winStartYear - 1469 + 1
return dayOfMonth, punjabiMonths[monthIdx], nsYear
end
V25.hijriMonthsUrdu = {"محرم","صفر","ربیع الاول","ربیع الثانی","جمادی الاول","جمادی الثانی","رجب","شعبان","رمضان","شوال","ذوالقعدہ","ذوالحجہ"}
V25.hijriMonthsEn = {"Muharram","Safar","Rabi-ul-Awwal","Rabi-ul-Thani","Jumada-ul-Awwal","Jumada-ul-Thani","Rajab","Shaban","Ramadan","Shawwal","Dhul-Qadah","Dhul-Hijjah"}
PS = PS or {}
PS.duaWanted = false
PS.duaGen = 0
PS.duaState = "idle"
PS.duaLastToggle = 0
duaListOverride = nil
V25.uiTextColor = nil
function V25.safeTextColor(v)
if type(v) == "number" then return v end
if type(v) == "string" then
local ok, c = pcall(function() return Color.parseColor(v) end)
if ok and c then return c end
end
return nil
end
function V25.norm(txt)
local t = tostring(txt or "")
t = t:lower()
t = t:gsub("\217\139","") t = t:gsub("\217\140","") t = t:gsub("\217\141","")
t = t:gsub("\217\142","") t = t:gsub("\217\143","") t = t:gsub("\217\144","")
t = t:gsub("\217\145","") t = t:gsub("\217\146","") t = t:gsub("\217\128","")
t = t:gsub("\217\147","") t = t:gsub("\216\140","")
t = t:gsub("\217\138","\219\140") t = t:gsub("\217\131","\218\169")
t = t:gsub("\216\169","\217\135") t = t:gsub("\219\129","\217\135") t = t:gsub("\216\162","\216\167") t = t:gsub("\216\165","\216\167")
t = t:gsub("[%s%p%c]","")
return t
end
V25.BOOKS = {}
-- Books/Naats/Bayanat data files se load hotay hain (V25.loadBooks, tracks banne se pehle)
function V25.urlDec(t)
return (string.gsub(tostring(t or ""), "%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end
function V25.cleanName(f)
local t = tostring(f or "")
if string.find(t, "%", 1, true) then t = V25.urlDec(t) end
t = string.gsub(t, "%.[Mm][Pp]3$", "")
t = string.gsub(t, "%.[Mm]4[Aa]$", "")
t = string.gsub(t, "%.[Ww][Aa][Vv]$", "")
-- English labels only: drop Urdu/Arabic/other non-English script from the
-- spoken title. The real filename is kept separately for playback.
t = string.gsub(t, "[\128-\255]+", " ")
t = string.gsub(t, "[_%-]", " ")
t = string.gsub(t, "[^%w%s%(%)%[%]%,%.%']", " ")
t = string.gsub(t, "%s+", " ")
t = string.gsub(t, "^[%s%(%)%[%]%,%.]+", "")
t = string.gsub(t, "[%s%(%)%[%]%,%.]+$", "")
if t == "" or not string.find(t, "%a") then t = "Audio Track" end
return t
end
function V25.gregToJD(y, m, d)
if m < 3 then y = y - 1 m = m + 12 end
local a = math.floor(y / 100)
local b = 2 - a + math.floor(a / 4)
return math.floor(365.25 * (y + 4716)) + math.floor(30.6001 * (m + 1)) + d + b - 1524
end
function V25.jdToHijri(jd)
local l = jd - 1948440 + 10632
local n = math.floor((l - 1) / 10631)
l = l - 10631 * n + 354
local j = math.floor((10985 - l) / 5316) * math.floor((50 * l) / 17719) + math.floor(l / 5670) * math.floor((43 * l) / 15238)
l = l - math.floor((30 - j) / 15) * math.floor((17719 * j) / 50) - math.floor(j / 16) * math.floor((15238 * j) / 43) + 29
local mo = math.floor((24 * l) / 709)
local dd = l - math.floor((709 * mo) / 24)
local yy = 30 * n + j - 30
return yy, mo, dd
end
function V25.islamicDateSimple()
local ok, hd, hm, hy, mUr, mEn = pcall(function()
local y = tonumber(os.date("%Y")) or 2026
local m = tonumber(os.date("%m")) or 1
local d = tonumber(os.date("%d")) or 1
local yy, mm = y, m
if mm < 3 then yy = yy - 1 mm = mm + 12 end
local a = math.floor(yy / 100)
local b = 2 - a + math.floor(a / 4)
local jd = math.floor(365.25 * (yy + 4716)) + math.floor(30.6001 * (mm + 1)) + d + b - 1524
jd = jd + (tonumber(V25.HIJRI_OFFSET_DAYS) or 0)
local l = jd - 1948440 + 10632
local n = math.floor((l - 1) / 10631)
l = l - 10631 * n + 354
local j = math.floor((10985 - l) / 5316) * math.floor((50 * l) / 17719) + math.floor(l / 5670) * math.floor((43 * l) / 15238)
l = l - math.floor((30 - j) / 15) * math.floor((17719 * j) / 50) - math.floor(j / 16) * math.floor((15238 * j) / 43) + 29
local hm2 = math.floor((24 * l) / 709)
local hd2 = l - math.floor((709 * hm2) / 24)
local hy2 = 30 * n + j - 30
local fnEn = {"Muharram","Safar","Rabi-ul-Awwal","Rabi-ul-Thani","Jumada-ul-Awwal","Jumada-ul-Thani","Rajab","Shaban","Ramadan","Shawwal","Dhul-Qadah","Dhul-Hijjah"}
local e1 = (V25.hijriMonthsEn and V25.hijriMonthsEn[hm2]) or fnEn[hm2] or ("Month " .. tostring(hm2))
local u1 = (V25.hijriMonthsUrdu and V25.hijriMonthsUrdu[hm2]) or ("\217\133\219\129\219\140\217\134\219\129 " .. tostring(hm2))
return hd2, hm2, hy2, u1, e1
end)
if ok and hd then return hd, hm, hy, mUr, mEn end
return nil
end
function V25.islamicLineRoman()
local hd, hm, hy, mUr, mEn = V25.islamicDateSimple()
if not hd then return "Islamic Calendar: " .. tostring(os.date("%d-%m-%Y")) end
return "Islamic Calendar: " .. tostring(hd) .. " " .. tostring(mEn) .. " " .. tostring(hy) .. " AH"
end
function V25.islamicLineUrdu()
local hd, hm, hy, mUr, mEn = V25.islamicDateSimple()
if not hd then return "\216\167\216\179\217\132\216\167\217\133\219\140 \216\170\216\167\216\177\219\140\216\174: " .. tostring(os.date("%d-%m-%Y")) end
return "\216\167\216\179\217\132\216\167\217\133\219\140 \216\170\216\167\216\177\219\140\216\174: " .. tostring(hd) .. " " .. tostring(mUr) .. " " .. tostring(hy) .. " \218\190"
end
function V25.islamicDateLine() return V25.islamicLineRoman() end
function V25.islamicDateLineUrdu() return V25.islamicLineUrdu() end
function V25.refreshIslamicDateViews()
pcall(function()
if screen ~= "home" then return end
local v1 = _G["txtIslamicDate"]
if v1 then v1.setText(V25.islamicDateLine()) end
local v2 = _G["txtIslamicDateUrdu"]
if v2 then v2.setText(V25.islamicDateLineUrdu()) end
end)
end
function V25.startDateTick()
local ok, err = pcall(function()
if V25.dateTick then handler.removeCallbacks(V25.dateTick) end
V25.dateTick = Runnable({run = function()
pcall(function() V25.refreshIslamicDateViews() end)
pcall(function() handler.postDelayed(V25.dateTick, 60000) end)
end})
handler.postDelayed(V25.dateTick, 60000)
pcall(function() V25.refreshIslamicDateViews() end)
end)
if not ok then showErrorDialog("Islamic calendar tick error", err) end
end
local function calcTahajjud(maghrib, fajr)
local mh, mm = maghrib:match("(%d+):(%d+)")
local fh, fm = fajr:match("(%d+):(%d+)")
if not mh or not fh then return "--:--" end
local m_mins = tonumber(mh)*60 + tonumber(mm)
local f_mins = tonumber(fh)*60 + tonumber(fm) + 1440
local diff = f_mins - m_mins
local lastThirdStart = m_mins + math.floor(diff * 2 / 3)
local h = math.floor(lastThirdStart / 60) % 24
local min = lastThirdStart % 60
return string.format("%02d:%02d to %02d:%02d", h, min, tonumber(fh)%24, tonumber(fm))
end
local lastPrayerFetchDate = prefs.getString("lastPrayerFetchDate", "")
M.todayDateString = function()
return os.date("%Y-%m-%d")
end
M.currentBatteryPercent = function()
local pct = -1
pcall(function()
local bm = activity.getSystemService(Context.BATTERY_SERVICE)
pct = bm.getIntProperty(4)
end)
return pct
end
M.fetchPrayerTimes = function(c, cntry, onDone)
Thread(Runnable{
run=function()
local function tryEndpoint(urlStr)
local ok, res = pcall(function()
local conn = URL(urlStr).openConnection()
conn.setConnectTimeout(4000) conn.setReadTimeout(6000)
local reader = BufferedReader(InputStreamReader(conn.getInputStream()))
local out = "" local line = reader.readLine()
while line do out = out..line line = reader.readLine() end
reader.close() return out
end)
if ok and res and res:find('"Fajr"') then return res end
return nil
end
local adj = 0
local adjQ = ""
local todayApiDate = os.date("%d-%m-%Y")
local byCity = "https://api.aladhan.com/v1/timingsByCity/"..todayApiDate.."?city="..URLEncoder.encode(c).."&country="..URLEncoder.encode(cntry).."&method=1"..adjQ
local byAddress = "https://api.aladhan.com/v1/timingsByAddress/"..todayApiDate.."?address="..URLEncoder.encode(c..", "..cntry).."&method=1"..adjQ
local result = tryEndpoint(byCity)
if not result then result = tryEndpoint(byAddress) end
local success = (result ~= nil)
activity.runOnUiThread(Runnable{
run=function()
local ok = false
if success and result then
local f = result:match('"Fajr":"(.-)"')
local d = result:match('"Dhuhr":"(.-)"')
local a = result:match('"Asr":"(.-)"')
local m = result:match('"Maghrib":"(.-)"')
local i = result:match('"Isha":"(.-)"')
local sr = result:match('"Sunrise":"(.-)"')
local tzName = result:match('"timezone":"(.-)"') or savedPrayerTimezone
if f then
savedCity = c savedCountry = cntry
savedPrayerTimezone = tzName or savedPrayerTimezone
prayerFajr = f prayerDhuhr = d prayerAsr = a prayerMaghrib = m prayerIsha = i
if sr then prayerSunrise = sr end
lastPrayerFetchDate = M.todayDateString()
prefs.edit().putString("userCity", c).putString("userCountry", cntry).putString("pFajr", f).putString("pDhuhr", d).putString("pAsr", a).putString("pMaghrib", m).putString("pIsha", i).putString("pSunrise", prayerSunrise).putString("prayerTimeZone", savedPrayerTimezone).putString("lastPrayerFetchDate", lastPrayerFetchDate).apply()
pcall(function() scheduleCityAzans() end)
ok = true
end
end
if onDone then onDone(ok) end
end
})
end
}).start()
end
M.openLinkAndClose = function(urlStr)
pcall(function() activity.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(urlStr))) activity.finish() end)
end
local _recData = V25.loadData("reciters.txt") or V25.loadData("reciters-surah.txt") or {}
local reciters = _recData.reciters or { {name="Mishary Rashid Alafasy", url="https://server8.mp3quran.net/afs/"} }
M.buildQuranUrl = function(reciterIdx, surahIdx)
local r = reciters[reciterIdx]
if r.isDI then
local diId = 59423 + surahIdx
return r.url .. diId .. ".mp3"
else
return r.url .. string.format("%03d", surahIdx) .. ".mp3"
end
end
M.findReciterIndexByName = function(name)
if not name or name == "" then return 1 end
for i, r in ipairs(reciters) do
if r.name == name then return i end
end
return 1
end
M.fetchRecitersFromAPI = function()
local ok, jsonStr = pcall(function()
local conn = URL("https://www.mp3quran.net/api/v3/reciters?language=eng").openConnection()
conn.setConnectTimeout(5000) conn.setReadTimeout(8000)
local reader = BufferedReader(InputStreamReader(conn.getInputStream()))
local res = "" local line = reader.readLine()
while line do res = res..line line = reader.readLine() end
reader.close() return res
end)
if not ok or not jsonStr then return nil end
local newList = {}
pcall(function()
local JSONObject = luajava.bindClass("org.json.JSONObject")
local root = JSONObject(jsonStr)
local arr = root.getJSONArray("reciters")
for i=0, arr.length()-1 do
local r = arr.getJSONObject(i)
local name = tostring(r.getString("name"))
local moshafArr = r.getJSONArray("moshaf")
local chosenServer = nil
for j=0, moshafArr.length()-1 do
local m = moshafArr.getJSONObject(j)
if m.getInt("surah_total")==114 then chosenServer = tostring(m.getString("server")) break end
end
if chosenServer then
table.insert(newList, {name=name, url=chosenServer})
if #newList >= 51 then break end
end
end
end)
if #newList == 0 then return nil end
return newList
end
M.saveRecitersCache = function(list)
local parts = {}
for _, r in ipairs(list) do
if not r.isDI then table.insert(parts, r.name.."|"..r.url) end
end
prefs.edit().putString("recitersCache", table.concat(parts, ";;")).apply()
end
M.loadRecitersCache = function()
local s = prefs.getString("recitersCache", "")
if s == "" then return nil end
local list = {}
for entry in string.gmatch(s, "([^;]+);;?") do
local n, u = entry:match("^(.-)|(.+)$")
if n and u then table.insert(list, {name=n, url=u}) end
end
if #list == 0 then return nil end
return list
end
local diReciterEntry = reciters[1]
local extraPinnedReciters = _recData.pinned or {}
M.withoutPinnedDuplicates = function(list)
local filtered = {}
for _, r in ipairs(list) do
local nameLower = tostring(r.name):lower()
local isDup = false
for _, p in ipairs(extraPinnedReciters) do
if nameLower:find(p.name:lower():match("[%w]+%s*[%w%-]*$") or p.name:lower(), 1, true) then isDup = true break end
end
if not isDup then table.insert(filtered, r) end
end
return filtered
end
local cachedList = M.loadRecitersCache()
if cachedList then
local merged = {diReciterEntry}
for _, p in ipairs(extraPinnedReciters) do table.insert(merged, p) end
for _, r in ipairs(M.withoutPinnedDuplicates(cachedList)) do table.insert(merged, r) end
reciters = merged
end
local savedReciterName = prefs.getString("lastReciterName", "")
currentReciter = M.findReciterIndexByName(savedReciterName)
local lastPlayedReciter = currentReciter
M.refreshRecitersBackground = function()
if prefs.getString("lastRecitersFetchDate", "") == os.date("%Y-%m-%d") then return end
Thread(Runnable{run=function()
pcall(function() Thread.currentThread():setPriority(Thread.MIN_PRIORITY) end)
local liveList = M.fetchRecitersFromAPI()
if liveList then
local previouslySelectedName = (prefs.getString("favouriteReciterName", "") ~= "" and prefs.getString("favouriteReciterName", "")) or (reciters[currentReciter] and reciters[currentReciter].name or "")
local merged = {diReciterEntry}
for _, p in ipairs(extraPinnedReciters) do table.insert(merged, p) end
for _, r in ipairs(M.withoutPinnedDuplicates(liveList)) do table.insert(merged, r) end
handler.post(Runnable{run=function()
reciters = merged
M.saveRecitersCache(liveList)
pcall(function() prefs.edit().putString("lastRecitersFetchDate", os.date("%Y-%m-%d")).apply() end)
currentReciter = M.findReciterIndexByName(previouslySelectedName)
end})
end
end}).start()
end
local _surahData = V25.loadData("surahs-paras.txt") or {}
local surahNames = _surahData.surahNames or _recData.surahNames or {}
local paraSurahStart = _surahData.paraSurahStart or {}
local paraFirstAyah = _surahData.paraFirstAyah or {}
local surahAyahCounts = _surahData.surahAyahCounts or {}
-- v3.2.8: translations.txt (92KB) Home ke liye zaroori nahi, is liye
-- startup par load/parse nahi hota. Pehli dafa jab tarjuma/player/
-- settings khulega tab ensureTranslations() load karega.
local _transData = nil
local URLBASES = {}
local V25_TRANSLATION_LABELS = {}
local V25_KZ = ""
local HUS, IRS = "", ""
function V25.ensureTranslations()
if _transData then return _transData end
_transData = V25.loadData("translations.txt") or {}
URLBASES = _transData.urlBases or {}
V25.items = _transData.items or V25.items
V25.files = _transData.files or V25.files
V25.qariItems = _transData.qariItems or V25.qariItems
V25.qariFiles = _transData.qariFiles or V25.qariFiles
V25.modes = _transData.modes or {}
V25_TRANSLATION_LABELS = {}
for _, _l in ipairs(_transData.labels or {}) do table.insert(V25_TRANSLATION_LABELS, _l) end
V25_KZ = _transData.kz or ""
HUS = _transData.hus or ""
IRS = _transData.irs or ""
for _, q in ipairs(_transData.urduNew or {}) do
V25.qariItems[q.k] = q.i
V25.qariFiles[q.k] = q.n or (q.us and V25.mkUSufFiles(q.us, q.tail)) or (q.fn == "hindi" and M.hindiTranslationFiles()) or (q.suf and q.suf:find("%%02d") and V25.mkPFiles(q.suf)) or V25.mkQFiles(q.suf, q.pre)
V25.modes[q.l] = {kind="qari", key=q.k, label=q.lb or ("Urdu Tarjuma: " .. q.l .. " (poora surah)")}
table.insert(V25_TRANSLATION_LABELS, q.l)
end
return _transData
end
local _lazyCache = {}
M.urduTranslationFiles = function()
if not _lazyCache.urdu then local t = V25.loadData("translations.txt") _lazyCache.urdu = (t and t.urdu) or {} end
return _lazyCache.urdu
end
M.buildUrduSurahUrl = function(surahIdx)
V25.ensureTranslations()
local fn = M.urduTranslationFiles()[surahIdx]
if not fn then return nil end
return URLBASES.urdu .. fn:gsub(" ", "%%20")
end
local function urlEncodeBytes(str)
return (str:gsub("[^%w%-%.%_%~]", function(c) return string.format("%%%02X", string.byte(c)) end))
end
M.hindiTranslationFiles = function()
if not _lazyCache.hindi then local t = V25.loadData("translations.txt") _lazyCache.hindi = (t and t.hindi) or {} end
return _lazyCache.hindi
end
M.buildHindiSurahUrl = function(surahIdx)
V25.ensureTranslations()
local fn = M.hindiTranslationFiles()[surahIdx]
if not fn then return nil end
return URLBASES.hindi .. urlEncodeBytes(fn)
end
M.punjabiTranslationFiles = function() return M.hindiTranslationFiles() end
M.buildPunjabiSurahUrl = function(surahIdx)
local fn = M.punjabiTranslationFiles()[surahIdx]
if not fn then return nil end
return URLBASES.punjabi .. urlEncodeBytes(fn)
end
M.englishTranslationFiles = function()
if not _lazyCache.english then local t = V25.loadData("translations.txt") _lazyCache.english = (t and t.english) or {} end
return _lazyCache.english
end
M.buildEnglishSurahUrl = function(surahIdx)
V25.ensureTranslations()
local fn = M.englishTranslationFiles()[surahIdx]
if not fn then return nil end
return URLBASES.english .. urlEncodeBytes(fn)
end
M.buildSindhiSurahUrl = function(surahIdx)
V25.ensureTranslations()
local fn = M.hindiTranslationFiles()[surahIdx]
if not fn then return nil end
return URLBASES.sindhi .. urlEncodeBytes(fn)
end
local function v25UrlEncodeBytes(str)
return (str:gsub("[^%w%-%.%_%~]", function(c) return string.format("%%%02X", string.byte(c)) end))
end
M.buildV25WholeTrack = function(mode, surahIdx)
V25.ensureTranslations()
local cfg = V25.modes[mode]
if not cfg or surahIdx < 1 or surahIdx > 114 then return nil, nil end
local files, item
if cfg.kind == "qari" then
files, item = V25.qariFiles[cfg.key], V25.qariItems[cfg.key]
else
files, item = V25.files[cfg.key], V25.items[cfg.key]
end
local fn = files and files[tostring(surahIdx)]
if not fn or not item then return nil, nil end
local url = "https://archive.org/download/" .. item .. "/" .. v25UrlEncodeBytes(fn)
local pathName = "v27_" .. cfg.key .. "_surah_" .. string.format("%03d", surahIdx) .. ".mp3"
return url, pathName
end
function V25.mkQFiles(suf, pre)
local t = {}
for i = 1, 114 do t[tostring(i)] = (pre or "") .. string.format("%03d", i) .. suf end
return t
end
function V25.mkUSufFiles(us, tail)
local t, i = {}, 0
for sfx in us:gmatch("[^|]+") do i = i + 1 t[tostring(i)] = string.format("%03d", i) .. sfx .. (tail or ".mp3") end
return t
end
function V25.mkPFiles(pre)
local t = {}
for i = 1, 30 do t[tostring(i)] = string.format(pre, i) end
return t
end
function V25.mkKZFiles()
local t={} local i=1
for x in string.gmatch(V25_KZ,"[^|]+") do t[tostring(i)]=string.format("%03d",i).."Surah"..x..".mp3" i=i+1 end
t["1"]="001 Surah Fatiha.mp3" return t end
local farsiVoice = prefs.getString("farsiAyahVoice", "Fooladvand")
M.saveFarsiVoice = function(v)
farsiVoice = v
prefs.edit().putString("farsiAyahVoice", v).apply()
end
M.buildFarsiAyahUrl = function(surahIdx, ayahNum)
local folder = (farsiVoice == "Makarem") and "Makarem_Kabiri_16Kbps" or "Fooladvand_Hedayatfar_40Kbps"
return "https://everyayah.com/data/translations/" .. folder .. "/" .. string.format("%03d%03d", surahIdx, ayahNum) .. ".mp3"
end
local ADHAN_ARCHIVE="https://archive.org/download/90---azan---90---azan--many----sound----mp3---alazan/"
local AZAN_TRACKS = { {name="Adhan 1 (Archive)", url=ADHAN_ARCHIVE.."001-.mp3"}, {name="Adhan 2 (Archive)", url=ADHAN_ARCHIVE.."002--.mp3"}, {name="Adhan 3 (Archive)", url=ADHAN_ARCHIVE.."003--.mp3"}, {name="Adhan 4 (Archive)", url=ADHAN_ARCHIVE.."004----1.mp3"}, {name="Adhan 5 (Archive)", url=ADHAN_ARCHIVE.."005----2.mp3"}, {name="Adhan 6 (Archive)", url=ADHAN_ARCHIVE.."006--.mp3"}, {name="Adhan 7 (Archive)", url=ADHAN_ARCHIVE.."007--.mp3"}, {name="Adhan 8 (Archive)", url=ADHAN_ARCHIVE.."008--.mp3"}, {name="Adhan 9 (Archive)", url=ADHAN_ARCHIVE.."009--.mp3"}, {name="Adhan 10 (Archive)", url=ADHAN_ARCHIVE.."010--.mp3"}, {name="Adhan Makkah (IslamCan)", url="https://www.islamcan.com/audio/adhan/azan3.mp3"}, {name="Adhan (IslamCan 4)", url="https://www.islamcan.com/audio/adhan/azan4.mp3"}, {name="Adhan (IslamCan 5)", url="https://www.islamcan.com/audio/adhan/azan5.mp3"}, {name="Adhan (IslamCan 7)", url="https://www.islamcan.com/audio/adhan/azan7.mp3"}, {name="Adhan (IslamCan 10)", url="https://www.islamcan.com/audio/adhan/azan10.mp3"}, }
M.getAzanLocalPath = function(i) return azanAudioDir .. "azan_" .. tostring(i) .. ".mp3" end
local translationMode = prefs.getString("translationMode", "Off")
if translationMode == "Chinese" then translationMode = "Off" end
if translationMode=="Waheed Zafar" or translationMode=="Urdu Audio - Whole Surah (Waheed Zafar)" or translationMode=="Urdu Whole-Surah (Waheed Zafar)" then translationMode="Urdu (Waheed Zafar)" end
if translationMode=="Shakir Qasmi" or translationMode=="Urdu Audio - Whole Surah (Shakir Qasmi)" or translationMode=="Urdu Whole-Surah (Shakir Qasmi)" then translationMode="Urdu (Shakir Qasmi)" end
prefs.edit().putString("translationMode",translationMode).apply()
M.saveTranslationMode = function(v)
translationMode = v
prefs.edit().putString("translationMode", v).apply()
end
local ayahAudioDir = duaAudioDir:gsub("Dua_Audio", "Ayah_Audio")
M.buildAyahUrl = function(surahIdx, ayahNum)
return "https://everyayah.com/data/Alafasy_128kbps/" .. string.format("%03d%03d", surahIdx, ayahNum) .. ".mp3"
end
M.getAyahAudioLocal = function(surahIdx, ayahNum)
return ayahAudioDir .. "s" .. surahIdx .. "_a" .. ayahNum .. ".mp3"
end
M.buildUrduAyahUrl = function(surahIdx, ayahNum)
return "https://everyayah.com/data/translations/urdu_shamshad_ali_khan_46kbps/" .. string.format("%03d%03d", surahIdx, ayahNum) .. ".mp3"
end
M.getUrduAyahAudioLocal = function(surahIdx, ayahNum)
return ayahAudioDir .. "urdu_s" .. surahIdx .. "_a" .. ayahNum .. ".mp3"
end
M.buildFarhatAyahUrl = function(surahIdx, ayahNum)

M.buildKanzulAyahUrl = function(surahIdx, ayahNum)
return "https://archive.org/download/kanzul-iman-urdu-audio-translation/" .. string.format("%03d%03d", surahIdx, ayahNum) .. ".mp3"
end
M.getKanzulAyahAudioLocal = function(surahIdx, ayahNum)
return (string.gsub(M.getFarhatAyahAudioLocal(surahIdx, ayahNum), "farhat", "kanzul"))
end
return "https://everyayah.com/data/translations/urdu_farhat_hashmi/" .. string.format("%03d%03d", surahIdx, ayahNum) .. ".mp3"
end
M.getFarhatAyahAudioLocal = function(surahIdx, ayahNum)
return ayahAudioDir .. "farhat_s" .. surahIdx .. "_a" .. ayahNum .. ".mp3"
end
local urduVoice = prefs.getString("urduVoice", "Shamshad")
M.saveUrduVoice = function(v)
urduVoice = v
prefs.edit().putString("urduVoice", v).apply()
end
M.currentUrduAyahPair = function(surahIdx, n)
if urduVoice == "Kanzul" then return M.buildKanzulAyahUrl(surahIdx, n), M.getKanzulAyahAudioLocal(surahIdx, n) end
if urduVoice == "Farhat" then
return M.buildFarhatAyahUrl(surahIdx, n), M.getFarhatAyahAudioLocal(surahIdx, n)
else
return M.buildUrduAyahUrl(surahIdx, n), M.getUrduAyahAudioLocal(surahIdx, n)
end
end
M.buildEnglishAyahUrl = function(surahIdx, ayahNum)
return "https://everyayah.com/data/English/Sahih_Intnl_Ibrahim_Walk_192kbps/" .. string.format("%03d%03d", surahIdx, ayahNum) .. ".mp3"
end
M.getEnglishAyahAudioLocal = function(surahIdx, ayahNum)
return ayahAudioDir .. "english_s" .. surahIdx .. "_a" .. ayahNum .. ".mp3"
end
M.getFarsiAyahAudioLocal = function(surahIdx, ayahNum)
return ayahAudioDir .. "farsi_" .. string.lower(farsiVoice) .. "_s" .. surahIdx .. "_a" .. ayahNum .. ".mp3"
end
M.makeByteBuffer = function(size)
local ok, buf = pcall(function() return byte[size] end)
if ok and buf then return buf end
local ok2, buf2 = pcall(function() return luajava.newArray("byte", size) end)
if ok2 and buf2 then return buf2 end
return nil
end
local lastDownloadError = ""
M.directDownload = function(urlStr, destPath)
local conn, inStream, outStream
local ok, err = pcall(function()
conn = URL(urlStr).openConnection()
conn.setConnectTimeout(10000)
conn.setReadTimeout(15000)
conn.setInstanceFollowRedirects(true)
inStream = conn.getInputStream()
local _parent = File(destPath).getParentFile() if _parent and not _parent.exists() then _parent.mkdirs() end
outStream = FileOutputStream(destPath)
local usedUtil = pcall(function() LuaUtil.copyFile(inStream, outStream) end)
if not usedUtil then
local buffer = M.makeByteBuffer(4096)
if not buffer then error("byte buffer creation failed - no working array API found") end
local len = inStream.read(buffer)
while len and len > 0 do
outStream.write(buffer, 0, len)
len = inStream.read(buffer)
end
end
end)
pcall(function() if outStream then outStream:flush() end end)
pcall(function() if outStream then outStream:close() end end)
pcall(function() if inStream then inStream:close() end end)
pcall(function() if conn then conn:disconnect() end end)
if not ok then
lastDownloadError = tostring(err)
pcall(function() File(destPath).delete() end)
return false
end
local f = File(destPath)
if not f.exists() or f.length() < 1000 then
lastDownloadError = "file too small (" .. tostring(f.exists() and f.length() or 0) .. " bytes) - likely truncated"
pcall(function() f.delete() end)
return false
end
return true
end
M.downloadSequentially = function(items, index, doneCount, onProgress, onComplete)
if index > #items then
onComplete(doneCount)
return
end
local item = items[index]
Thread(Runnable{run=function()
pcall(function() Thread.currentThread():setPriority(Thread.MIN_PRIORITY) end)
local success = File(item.path).exists()
if not success then
success = M.directDownload(item.url, item.path)
end
local newDone = doneCount + (success and 1 or 0)
handler.postDelayed(function()
pcall(onProgress, newDone, index)
M.downloadSequentially(items, index + 1, newDone, onProgress, onComplete)
end, 40)
end}).start()
end
local paraNames = {}
for i=1,30 do local _ps = paraSurahStart[i] local _sn = _ps and surahNames[_ps] paraNames[i] = _sn and ("Para " .. i .. " (" .. _sn .. " se)") or ("Para " .. i) end
local wazaifCategories = {"General Zikr", "Morning Azkar", "Evening Azkar", "Protection", "Durood Shareef"}
local wazaifLabels = { "Bismillah", "SubhanAllah", "Alhamdulillah", "Allahu Akbar", "La Ilaha Illallah", "Astaghfirullah", "SubhanAllahi Wa Bihamdihi", "Hasbunallahu Wa Ni'mal Wakeel", "La Hawla Wa La Quwwata", "Ayatul Kursi", "Durood-e-Ibrahimi" }
local wazaifArabicText = { "بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ", "سُبْحَانَ اللَّهِ", "الْحَمْدُ لِلَّهِ", "اللَّهُ أَكْبَرُ", "لَا إِلَٰهَ إِلَّا اللَّهُ", "أَسْتَغْفِرُ اللَّهَ", "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", "حَسْبُنَا اللَّهُ وَنِعْمَ الْوَكِيلُ", "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ", "اللَّهُ لَا إِلَٰهَ إِلَّا هُوَ الْحَيُّ الْقَيُّومُ", "اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ" }
local _namesData = V25.loadData("names-ayahs.txt") or {}
local dailyAyahs = _namesData.dailyAyahs or {}
local asmaNabi = _namesData.asmaNabi or {}
local asmaUlHusna = _namesData.asmaUlHusna or {}
local AIO = "https://archive.org/download/"
M.SF = function(x) return "archive.org (" .. x .. ")" end
local spotlightList = {}
do
local maxLen = math.max(#dailyAyahs, #asmaUlHusna, #asmaNabi, #surahNames)
for i=1, maxLen do
if dailyAyahs[i] then table.insert(spotlightList, {kind="ayah", data=dailyAyahs[i]}) end
if asmaUlHusna[i] then table.insert(spotlightList, {kind="allahname", data=asmaUlHusna[i]}) end
if asmaNabi[i] then table.insert(spotlightList, {kind="nabiname", data=asmaNabi[i]}) end
if surahNames[i] then table.insert(spotlightList, {kind="surah", data=surahNames[i], surahIdx=i}) end
end
end
M.pickSpotlight = function()
if not spotlightList or #spotlightList == 0 then return {kind="surah", data="Al-Fatiha"} end
local idx = prefs.getInt("spotlightIndex", 0)
local item = spotlightList[(idx % #spotlightList) + 1]
prefs.edit().putInt("spotlightIndex", idx + 1).apply()
return item
end

-- ===== v3.2.4 additions (Namaz countdown, resume, favourite reciter,
-- WhatsApp ayah share, daily ayah notification, Urdu search) =====
local V32 = {}
V32.nextPrayerInfo = function(nowSec)
local times = {{"Fajr", prayerFajr}, {"Dhuhr", prayerDhuhr}, {"Asr", prayerAsr}, {"Maghrib", prayerMaghrib}, {"Isha", prayerIsha}}
local now = nowSec or os.time()
local t = os.date("*t", now)
local nowMins = t.hour * 60 + t.min
local bestName, bestClock, bestDiff = nil, nil, nil
for _, item in ipairs(times) do
local hh, mm = tostring(item[2] or ""):match("(%d+):(%d+)")
if hh and mm then
local diff = (tonumber(hh) * 60 + tonumber(mm)) - nowMins
if diff <= 0 then diff = diff + 1440 end
if not bestDiff or diff < bestDiff then bestName, bestClock, bestDiff = item[1], item[2], diff end
end
end
if not bestName then return nil end
return bestName, bestClock, bestDiff * 60 - t.sec
end
V32.countdownText = function(nowSec)
local name, clock, diffSec = V32.nextPrayerInfo(nowSec)
if not name then return "" end
local h = math.floor(diffSec / 3600)
local m = math.floor((diffSec % 3600) / 60)
local left = (h > 0) and (h .. " ghante " .. m .. " minute") or (m .. " minute")
return "Agli Namaz: " .. name .. " (" .. to12Hour(clock) .. ") - " .. left .. " baaki"
end
V32.homeTickToken = 0
V32.startHomeCountdown = function()
V32.homeTickToken = V32.homeTickToken + 1
local token = V32.homeTickToken
local task
task = Runnable({run = function()
if token ~= V32.homeTickToken or screen ~= "home" then return end
pcall(function() if txtNextPrayer then txtNextPrayer.setText(V32.countdownText()) end end)
handler.postDelayed(task, 30000)
end})
handler.postDelayed(task, 30000)
end
V32.favouriteReciterName = function() return prefs.getString("favouriteReciterName", "") end
V32.saveFavouriteReciter = function(idx)
local r = reciters[idx]
if not r then return false end
prefs.edit().putString("favouriteReciterName", r.name).apply()
currentReciter = idx
return true
end
V32.applyFavouriteReciter = function()
local fav = V32.favouriteReciterName()
if fav ~= "" then
local idx = M.findReciterIndexByName(fav)
if reciters[idx] and reciters[idx].name == fav then currentReciter = idx return true end
end
return false
end
V32.resumeLabel = function()
local name = surahNames[lastPlayedSurah] or ""
local rName = prefs.getString("lastReciterName", "")
local posMs = prefs.getInt("lastPositionMs", 0)
local posTxt = (prefs.getInt("lastPositionSurah", 0) == lastPlayedSurah and posMs > 5000) and (" - " .. ft(posMs) .. " se") or ""
return "Continue Listening: Surah " .. name .. posTxt .. ((rName ~= "") and (" (" .. rName .. ")") or "")
end
V32.openResume = function()
local rName = prefs.getString("lastReciterName", "")
if rName ~= "" then currentReciter = M.findReciterIndexByName(rName) end
showPlayer(lastPlayedSurah)
end
V32.lastResumeSaveAt = 0
V32.saveResumePosition = function(surahIdx, posMs)
local now = os.time()
if now - V32.lastResumeSaveAt < 5 then return end
if not posMs or posMs < 5000 then return end
V32.lastResumeSaveAt = now
pcall(function() prefs.edit().putInt("lastPositionSurah", surahIdx).putInt("lastPositionMs", math.floor(posMs)).apply() end)
end
V32.resumePositionFor = function(surahIdx)
if prefs.getInt("lastPositionSurah", 0) ~= surahIdx then return 0 end
local posMs = prefs.getInt("lastPositionMs", 0)
if posMs < 5000 then return 0 end
return posMs
end
V32.shareAyahWhatsApp = function(ayahText, refText)
if not ayahText or ayahText == "" then
Toast.makeText(activity, "Ayat text abhi load nahi hui, thoda intezar karein.", 0).show()
return
end
local shareText = ayahText .. "\n\n(" .. tostring(refText or "") .. ")\nQuran Majeed v3.2.9"
local ok = pcall(function()
local i = Intent(Intent.ACTION_SEND)
i.setType("text/plain")
i.setPackage("com.whatsapp")
i.putExtra(Intent.EXTRA_TEXT, shareText)
activity.startActivity(i)
end)
if not ok then
pcall(function()
local i = Intent(Intent.ACTION_SEND)
i.setType("text/plain")
i.putExtra(Intent.EXTRA_TEXT, shareText)
activity.startActivity(Intent.createChooser(i, "Share Ayat"))
end)
Toast.makeText(activity, "WhatsApp nahi mila, share menu khol diya hai.", 0).show()
end
end
V32.dailyAyahs = _namesData.v32DailyAyahs or dailyAyahs
V32.ayahForDay = function(dayNumber)
local n = tonumber(dayNumber) or tonumber(os.date("%j")) or 1
return V32.dailyAyahs[((n - 1) % #V32.dailyAyahs) + 1]
end
V32.dailyAyahEnabled = function() return prefs.getBoolean("dailyAyahNotification", false) end
V32.showDailyAyahNotification = function()
local a = V32.ayahForDay()
pcall(function()
local nm = activity.getSystemService(Context.NOTIFICATION_SERVICE)
if Build.VERSION.SDK_INT >= 26 then nm.createNotificationChannel(NotificationChannel("quran_daily_ayah", "Daily Ayah", NotificationManager.IMPORTANCE_DEFAULT)) end
local builder = Notification.Builder(activity)
if Build.VERSION.SDK_INT >= 26 then builder = Notification.Builder(activity, "quran_daily_ayah") end
builder.setContentTitle("Aaj ki Ayat - " .. a.ref)
builder.setContentText(a.ur)
pcall(function() builder.setStyle(Notification.BigTextStyle().bigText(a.ar .. "\n" .. a.ur .. "\n(" .. a.ref .. ")")) end)
builder.setSmallIcon(android.R.drawable.ic_dialog_info)
builder.setAutoCancel(true)
nm.notify(32, builder.build())
end)
end
V32.scheduleDailyAyah = function()
pcall(function() activity.registerReceiver(IntentFilter("quran_majeed_daily_ayah")) end)
pcall(function()
local am = activity.getSystemService(Context.ALARM_SERVICE)
local flags = PendingIntent.FLAG_UPDATE_CURRENT
if Build.VERSION.SDK_INT >= 23 then pcall(function() flags = flags + PendingIntent.FLAG_IMMUTABLE end) end
local pi = PendingIntent.getBroadcast(activity, 7320, Intent("quran_majeed_daily_ayah"), flags)
pcall(function() am.cancel(pi) end)
if not V32.dailyAyahEnabled() then return end
local cal = Calendar.getInstance()
cal.set(Calendar.HOUR_OF_DAY, 7)
cal.set(Calendar.MINUTE, 0)
cal.set(Calendar.SECOND, 0)
cal.set(Calendar.MILLISECOND, 0)
if cal.getTimeInMillis() <= os.time() * 1000 then cal.add(Calendar.DAY_OF_MONTH, 1) end
local scheduled = false
if Build.VERSION.SDK_INT >= 23 then
scheduled = pcall(function() am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.getTimeInMillis(), pi) end)
if not scheduled then pcall(function() am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, cal.getTimeInMillis(), pi) end) end
else
pcall(function() am.set(AlarmManager.RTC_WAKEUP, cal.getTimeInMillis(), pi) end)
end
end)
end
V32.surahNamesUrdu = _surahData.surahNamesUrdu or {}
pcall(function() V32.applyFavouriteReciter() end)

-- ===== What's New dialog: update ke baad pehli dafa notes.txt dikhao =====
V32.currentVersion = "3.2.9"
V32.whatsNewFallback = [[Assalamu Alaikum!

Quran Majeed version 3.2.9 is here.

FIX: Listening Library no longer hangs the phone. The 21 categories now open instantly, and each category loads only when you tap it.
FIX: The tool now opens even if a data file is missing or damaged on the phone. Keep internet on the first time.

NEW: LISTENING LIBRARY (More menu)
21 listening categories, 973 tracks in total:
Live Tilawat Radio Makkah and Madinah, Seerat, Sahaba Stories, Kids Stories, Durood and Azkar, More Tafseer (Tafsir Ibn Kathir Urdu, 115 parts), Hamd, Manqabat, Ramzan Bayanat, Muharram and Karbala Bayanat, Women Bayanat, Islamic Quiz (Zehni Azmaish, 158 episodes), Daily Dua, Friday Khutba, Qawwali, Sufi Kalam, Islamic Songs for Kids, Azaan Collection, Special Surahs (Yaseen, Al-Kahf, Al-Mulk), Ruqyah and Istikhara Dua.

NEW FEATURES:
1. My Favourites - save your favourite listening tracks.
2. Continue Listening - continue the last listening track where you left it.
3. Sleep Timer fixed - playback now pauses automatically after 15, 30, 45 or 60 minutes.
4. Download for offline listening from the player. Live radio plays online only.
5. Fast open is kept: Home opens first, data downloads quietly afterwards.

IMPORTANT: Keep internet on the first time after updating. The new category files will download once and save on your phone.

Naats 5,254, Bayanat 3,678, Audio Books 222 and Sahih al-Bukhari 7,563 hadith are still included.

Jazakumullah Khairan
Quran Majeed - Version 3.2.9
Developed by All Technology Update]]
V32.shouldShowWhatsNew = function(lastSeen, current)
return tostring(lastSeen or "") ~= tostring(current or V32.currentVersion)
end
V32.showWhatsNewDialog = function(text)
local body = tostring(text or "")
if body == "" then body = V32.whatsNewFallback end
pcall(function()
AlertDialog.Builder(activity)
.setTitle("Quran Majeed v" .. V32.currentVersion .. " - Kya Naya Hai?")
.setMessage(body)
.setCancelable(false)
.setPositiveButton("OK", {onClick=function(d, w)
pcall(function() prefs.edit().putString("lastSeenVersion", V32.currentVersion).apply() end)
end})
.show()
end)
end
V32.checkWhatsNew = function()
local lastSeen = ""
pcall(function() lastSeen = prefs.getString("lastSeenVersion", "") end)
if not V32.shouldShowWhatsNew(lastSeen, V32.currentVersion) then return end
-- v3.2.8: notes.txt network se nahi mangwaya jata (woh thread Lua lock
-- pakad kar UI rokta tha). Built-in fallback hi dikhaya jata hai.
handler.postDelayed(function() V32.showWhatsNewDialog(V32.whatsNewFallback) end, 1500)
end
local function dailyDuas()
if not _lazyCache.dailyDuas then
_lazyCache.dailyDuas = V25.loadData("duas.txt") or {}
end
return _lazyCache.dailyDuas
end
M.getDuaAudioLocal = function(d)
if d and d.listen then return listeningAudioDir .. tostring(d.cacheKey or "listen") .. ".mp3" end
if d and d.book then return bookAudioDir .. tostring(d.cacheKey or "book") .. ".mp3" end
return duaAudioDir .. "dua_" .. slug(d.cacheKey or d.title) .. ".mp3"
end
local fullQuranVoices = { {name="Al-Minshawi (Moratal) + Urdu (Shamshad Ali Khan)", url="https://archive.org/download/FullQuranByALMINSHAWIMORAT356856856835635853xedUrduByShamshadAliKhan64kb/full%20-quran-by-__ALMINSHAWI-MORATAL__mixed_urdu-by-Shamshad-%20Ali-%20Khan-64kb.mp3", file="fullquran_minshawi_urdu.mp3"}, {name="Al-Hosary + Urdu (Shamshad Ali Khan)", url="https://archive.org/download/FullQuranByAlhosaryTeacherWithoutKidsMixedUr356858633568353535686535368duByShamshadAliKhan64kb/full%20-quran-by-__alhosary__teacher__without__kids__mixed_urdu-by-Shamshad-%20Ali-%20Khan-64kb.mp3", file="fullquran_alhosary_urdu.mp3"} }
M.getFullQuranLocal = function(v) return duaAudioDir .. v.file end
local function hadithBooks()
if not _lazyCache.hadithBooks then
_lazyCache.hadithBooks = V25.loadData("hadith.txt") or {}
end
return _lazyCache.hadithBooks
end
M.buildHadithUrl = function(b) V25.ensureTranslations() return URLBASES.hadith .. urlEncodeBytes(b.file) end
M.getHadithLocal = function(b) return duaAudioDir .. "hadith_bukhari_" .. b.n .. ".mp3" end
M.israrTafseerFiles = function()
if not _lazyCache.israrTafseer then
local _israrFn = V25.loadData("israr-tafseer.txt")
_lazyCache.israrTafseer = (type(_israrFn) == "function" and _israrFn(surahNames)) or {}
end
return _lazyCache.israrTafseer
end
M.buildIsrarTafseerUrl = function(t) V25.ensureTranslations() return URLBASES.israrTafseer .. urlEncodeBytes(t.file) end
M.getIsrarTafseerLocal = function(t) return duaAudioDir .. "tafseer_israr_" .. t.n .. ".mp3" end
M.buildNawawiUrl = function(n) V25.ensureTranslations() return URLBASES.nawawi .. string.format("nawawi%02d_64kb.mp3", n) end
M.getNawawiLocal = function(n) return duaAudioDir .. "nawawi_" .. n .. ".mp3" end
local bookmarksStr = prefs.getString("bookmarks", "")
local bookmarks = {}
if bookmarksStr ~= "" then for s in string.gmatch(bookmarksStr, "([^,]+)") do table.insert(bookmarks, tonumber(s)) end end
local pinnedStr = prefs.getString("pinnedSurahs", "")
local pinned = {}
if pinnedStr ~= "" then for s in string.gmatch(pinnedStr, "([^,]+)") do pinned[tonumber(s)] = true end end
local deletedStr = prefs.getString("deletedSurahs", "")
local deletedSurahs = {}
if deletedStr ~= "" then for s in string.gmatch(deletedStr, "([^,]+)") do deletedSurahs[tonumber(s)] = true end end
M.saveBookmarks = function() prefs.edit().putString("bookmarks", table.concat(bookmarks, ",")).apply() end
M.savePinned = function() local arr = {} for k,v in pairs(pinned) do if v then table.insert(arr, k) end end prefs.edit().putString("pinnedSurahs", table.concat(arr, ",")).apply() end
M.saveDeleted = function() local arr = {} for k,v in pairs(deletedSurahs) do if v then table.insert(arr, k) end end prefs.edit().putString("deletedSurahs", table.concat(arr, ",")).apply() end
M.saveLastPlayed = function(s_index, r_index)
local rName = reciters[r_index] and reciters[r_index].name or ""
prefs.edit().putInt("lastSurah", s_index).putString("lastReciterName", rName).apply()
lastPlayedSurah = s_index
lastPlayedReciter = r_index
end
M.saveActiveTasbeehState = function() prefs.edit().putInt("activeCount", tasbeehCount).putInt("activeTarget", tasbeehTarget).putInt("activeWazeefa", currentWazeefaIndex).putBoolean("tasbeehBeep", tasbeehBeepEnabled).putBoolean("tasbeehVibrate", tasbeehVibrateEnabled).apply() end
M.playBeep = function() pcall(function() local r=import("android.media.RingtoneManager") local uri=r.getDefaultUri(r.TYPE_NOTIFICATION) r.getRingtone(activity,uri).play() end) end
M.doVibrate = function(ms) pcall(function() activity.getSystemService(Context.VIBRATOR_SERVICE).vibrate(ms) end) end
M.hideKeyboard = function(view) pcall(function() activity.getSystemService(Context.INPUT_METHOD_SERVICE).hideSoftInputFromWindow(view.getWindowToken(), 0) end) end
M.showPlaybackNotification = function(title, text) pcall(function() local nm = activity.getSystemService(Context.NOTIFICATION_SERVICE) if Build.VERSION.SDK_INT >= 26 then nm.createNotificationChannel(NotificationChannel("quran_audio_v2", "Quran Playback", NotificationManager.IMPORTANCE_DEFAULT)) end local builder = Notification.Builder(activity) if Build.VERSION.SDK_INT >= 26 then builder = Notification.Builder(activity, "quran_audio_v2") end
local piFlags = PendingIntent.FLAG_UPDATE_CURRENT
if Build.VERSION.SDK_INT >= 23 then pcall(function() piFlags = piFlags + PendingIntent.FLAG_IMMUTABLE end) end
local ciOk, ciErr = pcall(function()
local pi = PendingIntent.getActivity(activity, 0, Intent(activity, activity.getClass()), piFlags)
builder.setContentIntent(pi)
end)
local isPlayingNow = (mp and mp.isPlaying()) or (duaMp and duaMp.isPlaying())
local actOk, actErr = pcall(function()
local prevPI = PendingIntent.getBroadcast(activity, 2, Intent("quran_majeed_prev"), piFlags)
local playPausePI = PendingIntent.getBroadcast(activity, 1, Intent("quran_majeed_playpause"), piFlags)
local nextPI = PendingIntent.getBroadcast(activity, 3, Intent("quran_majeed_next"), piFlags)
builder.addAction(android.R.drawable.ic_media_previous, "Previous", prevPI)
builder.addAction(isPlayingNow and android.R.drawable.ic_media_pause or android.R.drawable.ic_media_play, isPlayingNow and "Pause" or "Play", playPausePI)
builder.addAction(android.R.drawable.ic_media_next, "Next", nextPI)
end)
if not actOk and not PS.notifActionErrorShown then
PS.notifActionErrorShown = true
Toast.makeText(activity, "Notification controls add nahi ho sakay - error: " .. tostring(actErr), 1).show()
end
builder.setContentTitle(title).setContentText(text).setSmallIcon(android.R.drawable.ic_media_play).setOngoing(true)
nm.notify(1, builder.build()) end) end
M.cancelNotification = function() pcall(function() activity.getSystemService(Context.NOTIFICATION_SERVICE).cancel(1) end) end
M.startSleepTimer = function()
if sleepTimerMinutes <= 0 then targetSleepTime = 0 return end
local playing = false
pcall(function() if mp and mp.isPlaying() then playing = true end end)
pcall(function() if duaMp and duaMp.isPlaying() then playing = true end end)
if not playing then return end
if targetSleepTime > os.time() then return end
targetSleepTime = os.time() + (sleepTimerMinutes * 60)
if V27.sleepPoll then pcall(function() handler.removeCallbacks(V27.sleepPoll) end) end
V27.sleepPoll = Runnable({run=function()
if targetSleepTime <= 0 then return end
if os.time() >= targetSleepTime then
targetSleepTime = 0
pcall(function() if mp and mp.isPlaying() then mp.pause() end end)
pcall(function() if duaMp and duaMp.isPlaying() then duaMp.pause() end end)
PS.duaWanted = false PS.duaState = "paused"
Toast.makeText(activity, "Sleep timer: playback paused. Good night.", 1).show()
return
end
handler.postDelayed(V27.sleepPoll, 5000)
end})
handler.postDelayed(V27.sleepPoll, 5000)
end
V27.cycleSleepTimer = function()
local vals = {0, 15, 30, 45, 60}
local idx = 1
for i, v in ipairs(vals) do if v == sleepTimerMinutes then idx = i break end end
sleepTimerMinutes = vals[(idx % #vals) + 1]
prefs.edit().putInt("sleepTimerMinutes", sleepTimerMinutes).apply()
targetSleepTime = 0
if sleepTimerMinutes > 0 then M.startSleepTimer() end
local msg = (sleepTimerMinutes == 0) and "Sleep timer off" or ("Sleep timer " .. sleepTimerMinutes .. " minutes")
Toast.makeText(activity, msg, 0).show()
return msg
end
V27.sleepLabel = function() return (sleepTimerMinutes == 0) and "Sleep Timer: Off" or ("Sleep Timer: " .. sleepTimerMinutes .. " minutes") end
M.stopPlayer = function(onDone)
if updateTask then handler.removeCallbacks(updateTask) end
targetSleepTime = 0
local oldMp = mp
local oldDuaMp = duaMp
mp = nil
duaMp = nil
M.cancelNotification()
if oldMp or oldDuaMp then
Thread(Runnable{run=function()
if oldMp then pcall(function() oldMp.stop() end) pcall(function() oldMp.release() end) end
if oldDuaMp then pcall(function() oldDuaMp.stop() end) pcall(function() oldDuaMp.release() end) end
if onDone then handler.post(Runnable{run=function() pcall(onDone) end}) end
end}).start()
elseif onDone then
onDone()
end
end
function V25.downloadAudioFile(url, cachePath, label)
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(url))
req.setTitle(label)
req.setDescription("Quran Majeed - manual download")
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
local root = File(publicDownloadsRoot).getAbsolutePath()
local destination = File(cachePath).getAbsolutePath()
if destination:sub(1, #root + 1) ~= root .. "/" then
req.setDestinationUri(Uri.fromFile(File(cachePath)))
else
local relative = destination:sub(#root + 2)
local parent = File(cachePath).getParentFile()
if parent and not parent.exists() then parent.mkdirs() end
req.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, relative)
end
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then
Toast.makeText(activity, "Download shuru - khatam hone par is screen par Play karein (offline chalega).", 1).show()
else
showErrorDialog("Download Error - " .. tostring(label), err)
end
end
function V25.showStreamFailure(label, url, cachePath, retryFn)
local msg = "Online stream nahi chal saki.\n\n" .. tostring(label) .. "\n" .. tostring(url) ..
"\n\nv3.1 mein AUTO-DOWNLOAD band kar diya gaya hai (wahi phone ko hang kar raha tha). Ab aap khud chunein:"
local ok = pcall(function()
AlertDialog.Builder(activity)
.setTitle("⚠ Online stream fail")
.setMessage(msg)
.setPositiveButton("Retry online", {onClick=function() safeRun("Retry stream", retryFn) end})
.setNeutralButton("Download", {onClick=function() safeRun("Download audio", function() V25.downloadAudioFile(url, cachePath, label) end) end})
.setNegativeButton("Cancel", nil)
.show()
end)
if not ok then Toast.makeText(activity, "Online stream fail: " .. tostring(label), 1).show() end
end
M.playReliable = function(urls, cachePath, label, refreshFn, onComplete, startAt, endAt)
local urlList = (type(urls) == "table") and urls or {urls}
local tryStream
if not PS then PS = {} end
PS.duaWanted = true
PS.duaState = "loading"
if updateTask then pcall(function() handler.removeCallbacks(updateTask) end) end
if V25.clipTask then pcall(function() handler.removeCallbacks(V25.clipTask) end) end
local function startClipWatcher(p)
if not (endAt and endAt > 0) then return end
local endMs = math.floor(endAt * 1000)
local startMs = math.floor((startAt or 0) * 1000)
V25.clipTask = Runnable({run = function()
pcall(function()
if p and p.isPlaying() and p.getCurrentPosition() >= endMs then
p.pause() p.seekTo(startMs)
if onComplete then onComplete() elseif refreshFn then refreshFn() end
return
end
end)
handler.postDelayed(V25.clipTask, 800)
end})
handler.postDelayed(V25.clipTask, 800)
end
M.stopPlayer(function()
local urlIdx = 1
tryStream = function()
local url = urlList[urlIdx]
Toast.makeText(activity, "Loading: " .. label .. "...", 1).show()
if not PS.duaWanted and PS.duaState ~= "idle" then return end
PS.duaGen = (PS.duaGen or 0) + 1
local myGen = PS.duaGen
duaMp = MediaPlayer()
pcall(function() duaMp.setAudioStreamType(AudioManager.STREAM_MUSIC) end)
pcall(function() duaMp.setWakeMode(activity, PowerManager.PARTIAL_WAKE_LOCK) end)
local streamFailed = false
local dsOk = pcall(function() duaMp.setDataSource(url) end)
if not dsOk then
showErrorDialog("Audio Error - " .. tostring(label), "Audio source set nahi ho saka (setDataSource fail).\n\nLabel: " .. tostring(label) .. "\nURL: " .. tostring(url))
return
end
duaMp.setOnErrorListener(MediaPlayer.OnErrorListener{onError=function(p,w,e)
if PS.duaGen ~= myGen then return true end
if not PS.duaWanted then return true end
if streamFailed then return true end
streamFailed = true
if urlIdx < #urlList then
urlIdx = urlIdx + 1
pcall(function() duaMp.release() end)
tryStream()
return true
end
V25.showStreamFailure(label, url, cachePath, tryStream)
return true
end})
duaMp.setOnPreparedListener(MediaPlayer.OnPreparedListener{onPrepared=function(p)
if PS.duaGen ~= myGen then pcall(function() p.release() end) duaMp = nil return end
if not PS.duaWanted then pcall(function() p.pause() end) return end
PS.duaState = "playing"
local okp, errp = pcall(function()
applyPlaybackSpeed(p)
if startAt and startAt > 0 then p.seekTo(math.floor(startAt * 1000)) end
p.start()
startClipWatcher(p)
end)
M.startSleepTimer()
if not okp then showErrorDialog("Play Error - " .. tostring(label), errp) end
Toast.makeText(activity, "Playing: " .. label, 0).show()
if refreshFn then refreshFn() end
end})
duaMp.setOnCompletionListener(MediaPlayer.OnCompletionListener{onCompletion=function() if V25.clipTask then pcall(function() handler.removeCallbacks(V25.clipTask) end) V25.clipTask = nil end if onComplete then onComplete() elseif refreshFn then refreshFn() end end})
duaMp.prepareAsync()
end
if File(cachePath).exists() and File(cachePath).length() >= 1000 then
local fileSize = File(cachePath).length()
local ok = pcall(function()
duaMp = MediaPlayer()
pcall(function() duaMp.setAudioStreamType(AudioManager.STREAM_MUSIC) end)
pcall(function() duaMp.setWakeMode(activity, PowerManager.PARTIAL_WAKE_LOCK) end)
duaMp.setDataSource(cachePath)
duaMp.setOnErrorListener(MediaPlayer.OnErrorListener{onError=function(p,w,e)
Toast.makeText(activity, "Cached file (size: " .. fileSize .. " bytes) kharab nikli, online try kar rahe hain...", 0).show()
pcall(function() File(cachePath).delete() end)
pcall(function() duaMp.release() end)
duaMp = nil
tryStream()
return true
end})
duaMp.setOnPreparedListener(MediaPlayer.OnPreparedListener{onPrepared=function(p)
local okp, errp = pcall(function()
applyPlaybackSpeed(p)
if startAt and startAt > 0 then p.seekTo(math.floor(startAt * 1000)) end
p.start()
startClipWatcher(p)
end)
if not okp then showErrorDialog("Play Error (offline) - " .. tostring(label), errp) end
Toast.makeText(activity, "Playing (offline): " .. label, 0).show()
if refreshFn then refreshFn() end
end})
duaMp.setOnCompletionListener(MediaPlayer.OnCompletionListener{onCompletion=function() if V25.clipTask then pcall(function() handler.removeCallbacks(V25.clipTask) end) V25.clipTask = nil end if onComplete then onComplete() elseif refreshFn then refreshFn() end end})
duaMp.prepareAsync()
end)
if ok then return end
pcall(function() if duaMp then duaMp.release() end end)
duaMp = nil
pcall(function() File(cachePath).delete() end)
Toast.makeText(activity, "Cached file mein masla tha (size: " .. fileSize .. " bytes), dobara try kar rahe hain...", 0).show()
end
tryStream()
end)
end
local playerReady = false
local playIntentPending = false
local function togglePlayPause()
if PS.externalPlayback then
if PS.externalPreparing then
PS.externalPausePending=not PS.externalPausePending
if btnPlayPause then btnPlayPause.setText("Loading...") end
return
end
if not duaMp then showPlayer(currentIndex); return end
pcall(function()
if duaMp.isPlaying() then duaMp.pause(); isPaused=true; if btnPlayPause then btnPlayPause.setText("▶ "..tr("Play")) end
else
if duaMp.getDuration()>0 and duaMp.getCurrentPosition()>=duaMp.getDuration()-500 then duaMp.seekTo(0) end
duaMp.start(); isPaused=false; if btnPlayPause then btnPlayPause.setText("⏸ "..tr("Pause")) end
M.startSleepTimer()
end
end)
return
end
if not mp then return end
if not playerReady then
playIntentPending = true
pcall(function() if btnPlayPause then btnPlayPause.setText(tr("Loading...")) end end)
return
end
pcall(function()
if mp.isPlaying() then
mp.pause() isPaused=true
if btnPlayPause then btnPlayPause.setText("▶ " .. tr("Play")) end
targetSleepTime = 0
if surahNames[currentIndex] then M.showPlaybackNotification(surahNames[currentIndex], "Reciter: " .. (reciters[currentReciter] and reciters[currentReciter].name or "")) end
else
mp.start() isPaused=false
if btnPlayPause then btnPlayPause.setText("⏸ " .. tr("Pause")) end
M.startSleepTimer()
if surahNames[currentIndex] then M.showPlaybackNotification(surahNames[currentIndex], "Reciter: " .. (reciters[currentReciter] and reciters[currentReciter].name or "")) end
end
end)
end
local function seekForward()
local p=(PS.externalPlayback and duaMp) or mp
if p then pcall(function() local n=p.getCurrentPosition()+(seekSeconds*1000); if n>p.getDuration() then n=p.getDuration() end; p.seekTo(n); Toast.makeText(activity,"Forward "..seekSeconds.."s",0).show() end) end
end
local function seekRewind()
local p=(PS.externalPlayback and duaMp) or mp
if p then pcall(function() local n=p.getCurrentPosition()-(seekSeconds*1000); if n<0 then n=0 end; p.seekTo(n); Toast.makeText(activity,"Rewind "..seekSeconds.."s",0).show() end) end
end
local showHome, showSettings, showAbout, showFeedback, showSurahList, showPlayer, showTasbeeh, showBookmarksScreen, showNamesOfAllah, showReadingMode, showDailyDuas, showPara, showParaSurahs, playNextSurah, playPrevSurah, downloadSurah, confirmDelete, showAzan
M.bottomTabs = function(activeTab)
local function tabColor(tab) return (activeTab == tab) and appColorStr or "#00000000" end
local function tabTextColor(tab) return (activeTab == tab) and -1 or -12303292 end
return {LinearLayout, orientation=0, layout_width=-1, backgroundColor="#1A000000",
{Button, text="Home", textSize="13sp", layout_weight=1, backgroundColor=tabColor("home"), textColor=tabTextColor("home"), contentDescription="Home tab", onClick=function() safeRun("showHome", showHome) end},
{Button, text="Quran", textSize="13sp", layout_weight=1, backgroundColor=tabColor("quran"), textColor=tabTextColor("quran"), contentDescription="Quran tab", onClick=function() safeRun("showSurahList", showSurahList) end},
{Button, text="Duas", textSize="13sp", layout_weight=1, backgroundColor=tabColor("duas"), textColor=tabTextColor("duas"), contentDescription="Duas tab", onClick=function() safeRun("showDailyDuas", showDailyDuas) end},
{Button, text="More", textSize="13sp", layout_weight=1, backgroundColor=tabColor("more"), textColor=tabTextColor("more"), contentDescription="More tab", onClick=function() safeRun("showMore", showMore) end}
}
end
M.moreSubTabs = function(activeTab)
local function tabColor(tab) return (activeTab == tab) and appColorStr or "#00000000" end
local function tabTextColor(tab) return (activeTab == tab) and -1 or -12303292 end
return {HorizontalScrollView, layout_width=-1, backgroundColor="#1A000000",
{LinearLayout, orientation=0, layout_width="wrap_content",
{Button, text="Para", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("para"), textColor=tabTextColor("para"), contentDescription="30 Para tab", onClick=function() safeRun("showPara", showPara) end},
{Button, text="Tasbeeh", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("tasbeeh"), textColor=tabTextColor("tasbeeh"), contentDescription="Digital Tasbeeh tab", onClick=function() safeRun("showTasbeeh", showTasbeeh) end},
{Button, text="Bookmarks", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("bookmarks"), textColor=tabTextColor("bookmarks"), contentDescription="Bookmarks tab", onClick=function() safeRun("showBookmarksScreen", showBookmarksScreen) end},
{Button, text="Names", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("names"), textColor=tabTextColor("names"), contentDescription="99 Names tab", onClick=function() safeRun("showNamesOfAllah", showNamesOfAllah) end},
{Button, text="Prophet Names", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("asmanabi"), textColor=tabTextColor("asmanabi"), contentDescription="Blessed Names tab", onClick=function() safeRun("showAsmaNabi", showAsmaNabi) end},
{Button, text="Full Quran", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("fullquran"), textColor=tabTextColor("fullquran"), contentDescription="Poori Quran Continuous tab", onClick=function() safeRun("showFullQuranScreen", showFullQuranScreen) end},
{Button, text="Hadith", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("hadith"), textColor=tabTextColor("hadith"), contentDescription="Hadith tab", onClick=function() safeRun("showHadithScreen", showHadithScreen) end},
{Button, text="Tafseer 2", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("israr"), textColor=tabTextColor("israr"), contentDescription="Tafseer Israr Ahmad tab", onClick=function() safeRun("showIsrarTafseerScreen", showIsrarTafseerScreen) end},
{Button, text="40 Hadith", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("nawawi"), textColor=tabTextColor("nawawi"), contentDescription="40 Hadith Nawawi tab", onClick=function() safeRun("showNawawiScreen", showNawawiScreen) end},
{Button, text="Adhan", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("azan"), textColor=tabTextColor("azan"), contentDescription="Adhan audio tab", onClick=function() safeRun("showAzan", showAzan) end},
{Button, text="Menu", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("menu"), textColor=tabTextColor("menu"), contentDescription="Menu tab", onClick=function() safeRun("showSettings", showSettings) end},
{Button, text="Home", textSize="12sp", layout_width="72dp", backgroundColor=tabColor("home"), textColor=tabTextColor("home"), contentDescription="Back to Home tab", onClick=function() safeRun("showHome", showHome) end}
}
}
end
local duaPlayerIndex = 1
local audioDuasCache = {}
M.buildAudioDuasList = function()
audioDuasCache = {}
for _, d in ipairs(dailyDuas()) do if d.audio ~= "" then table.insert(audioDuasCache,d) end end
return audioDuasCache
end
M.buildSearchIndex = function()
local idx = {}
for i, name in ipairs(surahNames) do
table.insert(idx, {label="Surah: " .. name, searchText=name .. " " .. tostring(V32.surahNamesUrdu[i] or ""), action=function()
AlertDialog.Builder(activity).setTitle(name).setItems({"Play Surah", "Ayat-ba-Ayat Mode", "Ruku Mode", "Word-by-Word (Hifz)"}, {onClick=function(d, w)
if w == 0 then showPlayer(i)
elseif w == 1 then showAyahByAyah(i)
elseif w == 2 then showRukuMode(i)
elseif w == 3 then showWbwStartDialog(i) end
end}).show()
end})
end
for i, n in ipairs(paraNames) do
table.insert(idx, {label="Para " .. i .. ": " .. n, action=function()
showParaSurahs(i)
end})
end
for _, lang in ipairs({"Off", "Urdu", "Hindi", "Punjabi", "English", "Sindhi", "English (Mishary)", "Bengali", "French", "Pashto", "Farsi", "Urdu (Waheed Zafar)", "Urdu (Shakir Qasmi)"}) do
table.insert(idx, {label="Tarjuma: " .. lang, searchText=lang, action=function()
M.saveTranslationMode(lang)
Toast.makeText(activity, "Tarjuma set to " .. lang, 1).show()
showSurahList()
end})
end
for i, r in ipairs(reciters) do
local rName = r.name
table.insert(idx, {label="Reciter: " .. rName, searchText=rName, action=function()
currentReciter = i
Toast.makeText(activity, "Reciter set to " .. rName .. " - ab Surah select karein", 1).show()
showSurahList()
end})
end
for _, d in ipairs(dailyDuas()) do
if d.audio ~= "" then
table.insert(idx, {label="Dua (Audio): " .. d.title, searchText=(d.title.." "..tostring(d.en or "").." "..tostring(d.ur or "").." "..tostring(d.ar or "")), action=function()
M.buildAudioDuasList()
for ai, ad in ipairs(audioDuasCache) do if ad == d then showDuaPlayer(ai) return end end
end})
else
table.insert(idx, {label="Dua (Text): " .. d.title, searchText=(d.title.." "..tostring(d.en or "").." "..tostring(d.ur or "").." "..tostring(d.ar or "")), action=function()
local dlgBody = d.ar .. "\n\n" .. d.ur .. ((d.link and d.link ~= "") and ("\n\n" .. d.link) or "")
local dlg = AlertDialog.Builder(activity).setTitle(d.title).setMessage(dlgBody)
if d.link and d.link ~= "" then dlg.setNeutralButton("▶️ Online sunnein", {onClick=function() safeRun("Open source page", M.openLinkAndClose, d.link) end}) end
dlg.setPositiveButton("Copy", {onClick=function() V25.copyTextToClipboard(dlgBody) end})
dlg.setNegativeButton("Cancel", nil).show()
end})
end
end
return idx
end
M.buildAyahSearchResult = function(query)
local numPart = query:match("(%d+)%s*$")
if not numPart then return nil end
local ayahNum = tonumber(numPart)
local beforeNum = query:sub(1, #query - #numPart):gsub("%s+$", "")
if beforeNum == "" then return nil end
local surahIdx = tonumber(beforeNum)
if not surahIdx then
for i, name in ipairs(surahNames) do
if name:lower():find(beforeNum, 1, true) then surahIdx = i break end
end
end
if not surahIdx or not surahNames[surahIdx] then return nil end
local mx = surahAyahCounts[surahIdx] or 1
if ayahNum < 1 or ayahNum > mx then return nil end
return {label="Play: " .. surahNames[surahIdx] .. " - Ayat " .. ayahNum, action=function()
showAyahByAyah(surahIdx, ayahNum)
end}
end
function showHome()
screen = "home"
M.stopPlayer()
activity.getWindow().clearFlags(128)
local bgColor, textColor = M.getThemeColors()
local spot = M.pickSpotlight()
local searchIndex = nil
local _batt = M.currentBatteryPercent()
local _countdown = V32.countdownText()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor, focusable=true, focusableInTouchMode=true,
{TextView, text="Quran Majeed v3.2.9", textSize="24sp", typeface=Typeface.DEFAULT_BOLD, gravity="center", padding="10dp", textColor=appColorStr, contentDescription="Quran Majeed, version 3.2.9"},
{LinearLayout, orientation=0, layout_width=-1, padding="10dp", gravity="center_vertical",
{EditText, id="etHomeSearch", hint="Search Surah, Reciter, Dua (Arabic/Urdu/English)...", layout_weight=1, singleLine=true, textColor=textColor, hintTextColor="#888888", contentDescription="Search Quran, duas and translations"},
{Button, id="btnHomeSearch", text="Search", textSize="12sp", layout_marginLeft="4dp", backgroundColor=appColorStr, textColor=-1, contentDescription="Search"},
{Button, id="btnVoiceSearch", text="🎙", textSize="16sp", layout_marginLeft="4dp", backgroundColor="#1565C0", textColor=-1, contentDescription="Start voice search"}
},
{Spinner, id="homeSearchFilter", layout_width=-1, layout_marginLeft="10dp", layout_marginRight="10dp", contentDescription="Filter search results by type"},
{TextView, id="txtHomeSearchStatus", text="", textSize="11sp", textColor="#777777", padding="4dp"},
{ListView, id="homeSearchResults", layout_width=-1, layout_height="260dp"},
{ScrollView, id="homeScroll", layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, orientation=1, gravity="center_horizontal", padding="20dp", layout_width=-1, layout_height=-2,
{LinearLayout, orientation=1, layout_width=-1, padding="15dp", layout_marginBottom="15dp", backgroundColor="#1A000000",
{LinearLayout, orientation=0, layout_width=-1, gravity="center_vertical", layout_marginBottom="6dp",
{TextView, text=os.date("%d %B %Y (%A)"), textSize="12sp", textColor=textColor, layout_weight=1},
{TextView, text="🔋 " .. (_batt >= 0 and (_batt .. "%") or "?"), textSize="12sp", textColor=textColor}
},
{LinearLayout, orientation=1, layout_width=-1, gravity="center_horizontal", layout_marginBottom="10dp",
{TextView, id="txtIslamicDateUrdu", text=(function() local ok, r = pcall(V25.islamicLineUrdu) if ok and r then return r end return "" end)(), textSize="14sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor, gravity="center", layout_marginBottom="2dp"},
{TextView, id="txtIslamicDate", text=(function() local ok, r = pcall(V25.islamicLineRoman) if ok and r then return r end return "Islamic Calendar" end)(), textSize="12sp", textColor=textColor, gravity="center", layout_marginBottom="2dp"},
{TextView, text=(function() local ok, pd, pm, py = pcall(M.getPunjabiDate) if ok and pd then return "Punjabi: " .. tostring(pd) .. " " .. tostring(pm) .. ", " .. tostring(py) .. " Samat" end return "Punjabi" end)(), textSize="12sp", textColor=textColor, gravity="center"}
},
(spot.kind=="ayah") and {LinearLayout, orientation=1,
{TextView, text=tr("Ayat of the Day"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_marginBottom="5dp"},
{TextView, text=spot.data.ar, textSize="22sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor, gravity="right", layout_marginBottom="5dp"},
{TextView, text=spot.data.ur, textSize="16sp", textColor=textColor, gravity="right", layout_marginBottom="5dp"},
{TextView, text=spot.data.ref, textSize="12sp", textColor="#777777", gravity="left"}
} or (spot.kind=="allahname") and {LinearLayout, orientation=1,
{TextView, text="Name of Allah", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_marginBottom="5dp"},
{TextView, text=spot.data.ar, textSize="26sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor, gravity="center", layout_marginBottom="5dp"},
{TextView, text=spot.data.ro .. " - " .. spot.data.ur, textSize="14sp", textColor=textColor, gravity="center"}
} or (spot.kind=="nabiname") and {LinearLayout, orientation=1,
{TextView, text="Blessed Name of Prophet", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_marginBottom="5dp"},
{TextView, text=spot.data.ar, textSize="26sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor, gravity="center", layout_marginBottom="5dp"},
{TextView, text=spot.data.ro .. " - " .. spot.data.ur, textSize="14sp", textColor=textColor, gravity="center"}
} or {LinearLayout, orientation=1,
{TextView, text="Surah Spotlight", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_marginBottom="5dp"},
{TextView, text="Surah " .. spot.data, textSize="22sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor, gravity="center"}
}
},
{LinearLayout, orientation=1, layout_width=-1, padding="15dp", layout_marginBottom="20dp", backgroundColor="#1A000000",
{LinearLayout, orientation=0, layout_width=-1, gravity="center_vertical", layout_marginBottom="10dp",
{TextView, text=tr("Prayer Times") .. " ("..savedCity..")", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_weight=1},
{Button, text=tr("Update Location"), textSize="12sp", backgroundColor="#1976D2", textColor=-1, onClick=function()
local inputCity = EditText(activity) inputCity.setHint("City (e.g. Lahore, Dubai)") inputCity.setText(savedCity)
local inputCountry = EditText(activity) inputCountry.setHint("Country (e.g. Pakistan)") inputCountry.setText(savedCountry)
local dLayout = LinearLayout(activity) dLayout.setOrientation(LinearLayout.VERTICAL) dLayout.setPadding(30,20,30,20) dLayout.addView(inputCity) dLayout.addView(inputCountry)
AlertDialog.Builder(activity).setTitle(tr("Update Location")).setView(dLayout).setPositiveButton("Fetch Times", {onClick=function()
local c = inputCity.getText().toString()
local cntry = inputCountry.getText().toString()
if c ~= "" and cntry ~= "" then
Toast.makeText(activity, "Fetching exact times...", 1).show()
M.fetchPrayerTimes(c, cntry, function(ok)
if ok then
showHome() Toast.makeText(activity, "Updated successfully!", 0).show()
else
Toast.makeText(activity, "City not found ya network error.", 0).show()
end
end)
end
end}).setNegativeButton("Cancel", nil).show()
end}
},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="6dp",
{TextView, text="Fajr\n"..to12Hour(prayerFajr), textSize="13sp", textColor=textColor, layout_weight=1, gravity="center"},
{TextView, text="Sunrise\n"..to12Hour(prayerSunrise), textSize="13sp", textColor=textColor, layout_weight=1, gravity="center"},
{TextView, text="Dhuhr\n"..to12Hour(prayerDhuhr), textSize="13sp", textColor=textColor, layout_weight=1, gravity="center"}
},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="10dp",
{TextView, text="Asr\n"..to12Hour(prayerAsr), textSize="13sp", textColor=textColor, layout_weight=1, gravity="center"},
{TextView, text="Maghrib\n"..to12Hour(prayerMaghrib), textSize="13sp", textColor=textColor, layout_weight=1, gravity="center"},
{TextView, text="Isha\n"..to12Hour(prayerIsha), textSize="13sp", textColor=textColor, layout_weight=1, gravity="center"}
},
{TextView, text="Tahajjud Time: " .. calcTahajjud(prayerMaghrib, prayerFajr), textSize="14sp", typeface=Typeface.DEFAULT_BOLD, textColor="#8E24AA", gravity="center"},
{TextView, id="txtNextPrayer", text=_countdown, textSize="15sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, gravity="center", layout_marginTop="8dp", contentDescription=_countdown},
{Button, text=V32.resumeLabel(), textSize="14sp", layout_width=-1, layout_marginTop="10dp", backgroundColor="#FF8F00", textColor=-1, contentDescription=V32.resumeLabel(), onClick=function() safeRun("openResume", V32.openResume) end}
}
}},
M.bottomTabs("home")
})
M.applyWallpaper(mainLayout, bgColor)
pcall(function()
if etHomeSearch then
pcall(function() etHomeSearch.setHint("Search: Surah, Dua, Kalma, Kitaab, Episode...") end)
pcall(function() etHomeSearch.setOnLongClickListener(function() safeRun("showAdvancedSearch", showAdvancedSearch) return true end) end)
pcall(function()
local par = etHomeSearch.getParent()
if par then
local ab = Button(activity)
ab.setText("Advanced")
ab.setTextSize(12)
local tc = V25.safeTextColor(textColor)
if tc then pcall(function() ab.setTextColor(tc) end) end
par.addView(ab)
ab.setOnClickListener(function() safeRun("showAdvancedSearch", showAdvancedSearch) end)
end
end)
end
end)
etHomeSearch.clearFocus()
pcall(function() mainLayout.requestFocus() end)
M.hideKeyboard(etHomeSearch)
handler.postDelayed(function()
pcall(function() etHomeSearch.clearFocus() mainLayout.requestFocus() M.hideKeyboard(etHomeSearch) end)
end, 200)
local function runHomeSearch()
local q = tostring(etHomeSearch.getText()):lower()
if q == "" then
homeSearchResults.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, {}))
pcall(function() txtHomeSearchStatus.setText("") end)
else
if not searchIndex then searchIndex = M.buildSearchIndex() end
local matches = {}
local labels = {}
local ayahResult = M.buildAyahSearchResult(q)
if ayahResult then
table.insert(matches, ayahResult)
table.insert(labels, ayahResult.label)
end
local function fuzzyMatch(hay, needle)
hay=V25.norm(hay)
needle=V25.norm(needle)
if needle=="" then return true end
if hay:find(needle,1,true) then return true end
local j=1
for i=1,#hay do
if hay:sub(i,i)==needle:sub(j,j) then
j=j+1
if j>#needle then return true end
end
end
return false
end
local filterNames={"All","Surahs","Reciters","Translations","Duas"}
local filter=filterNames[(homeSearchFilter.getSelectedItemPosition() or 0)+1] or "All"
for _, item in ipairs(searchIndex) do
local label=item.label or ""
local allowed=(filter=="All") or
(filter=="Surahs" and (label:find("^Surah:") or label:find("^Play:"))) or
(filter=="Reciters" and label:find("^Reciter:")) or
(filter=="Translations" and label:find("^Tarjuma:")) or
(filter=="Duas" and label:find("^Dua "))
if allowed and fuzzyMatch(item.searchText or label,q) then
table.insert(matches,item) table.insert(labels,label)
if #matches>=100 then break end
end
end
pcall(function() txtHomeSearchStatus.setText(#matches .. " result(s) - tap one to play/select it") end)
homeSearchResults.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, labels))
homeSearchResults.onItemClick = function(l, v, p, i)
M.hideKeyboard(etHomeSearch)
if matches[i+1] then matches[i+1].action() end
end
end
end
local searchFilters={"All", "Surahs", "Reciters", "Translations", "Duas"}
homeSearchFilter.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, searchFilters))
homeSearchFilter.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function() runHomeSearch() end})
etHomeSearch.addTextChangedListener(TextWatcher{onTextChanged=function(c) runHomeSearch() end})
btnHomeSearch.onClick = function() M.hideKeyboard(etHomeSearch) runHomeSearch() end
btnVoiceSearch.onClick = function()
local ok, err = pcall(function()
local i=Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
i.putExtra(RecognizerIntent.EXTRA_PROMPT, "Speak a Surah, dua, reciter, or translation")
activity.startActivityForResult(i, 2606)
end)
if not ok then Toast.makeText(activity,"Speech recognition service is not available on this device.",1).show() end
end
V25.startDateTick()
V32.startHomeCountdown()
end
function showAzanPlayer(trackIndex)
if trackIndex<1 or trackIndex>#AZAN_TRACKS then return end
screen="azanplayer"
M.stopPlayer()
local track=AZAN_TRACKS[trackIndex]
local path=M.getAzanLocalPath(trackIndex)
local downloaded=File(path).exists() and File(path).length()>1000
local bgColor,textColor=M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout,id="mainLayout",orientation=1,padding="18dp",layout_width=-1,layout_height=-1,gravity="center",backgroundColor=bgColor,
{LinearLayout,orientation=0,layout_width=-1,gravity="center_vertical",
{Button,text="Back",contentDescription="Back to Adhan audio list",onClick=function() safeRun("showAzan", showAzan) end},
{TextView,text="Adhan Player",textSize="20sp",typeface=Typeface.DEFAULT_BOLD,textColor=appColorStr,layout_marginLeft="10dp"}
},
{TextView,id="azanPlayerState",text=downloaded and "Offline playback" or "Online streaming",textSize="13sp",textColor=appColorStr,layout_marginTop="14dp",gravity="center"},
{TextView,text=track.name,textSize="22sp",typeface=Typeface.DEFAULT_BOLD,textColor=appColorStr,layout_marginTop="8dp",gravity="center"},
{TextView,text=savedCity..", "..savedCountry,textSize="13sp",textColor=textColor,layout_marginTop="4dp",gravity="center"},
{SeekBar,id="azanSeekBar",layout_width=-1,layout_marginTop="20dp"},
{LinearLayout,orientation=0,layout_width=-1,gravity="center",layout_marginBottom="8dp",
{TextView,id="azanCurrentTime",text="00:00",layout_weight=1,gravity="center",textColor=textColor},
{TextView,id="azanTotalTime",text="00:00",layout_weight=1,gravity="center",textColor=textColor}
},
{LinearLayout,orientation=0,layout_width=-1,gravity="center",
{Button,text="⏮",layout_weight=1,contentDescription="Previous Adhan",onClick=function() if trackIndex>1 then showAzanPlayer(trackIndex-1) end end},
{Button,text="⏪ "..seekSeconds.."s",layout_weight=1.3,contentDescription="Rewind Adhan",onClick=function() if duaMp then pcall(function() local n=duaMp.getCurrentPosition()-seekSeconds*1000 duaMp.seekTo(math.max(0,n)) end) end end},
{Button,id="btnAzanPlay",text="▶ Play",layout_weight=1.5,contentDescription="Play or pause Adhan",onClick=function()
if duaMp then pcall(function() if duaMp.isPlaying() then duaMp.pause() btnAzanPlay.setText("▶ Play") else duaMp.start() btnAzanPlay.setText("⏸ Pause") end end)
else
btnAzanPlay.setText("Loading...")
local u=track.url
M.playReliable(u,path,track.name,nil,function() pcall(function() if btnAzanPlay then btnAzanPlay.setText("▶ Play") end end) end)
end
end},
{Button,text=seekSeconds.."s ⏩",layout_weight=1.3,contentDescription="Fast forward Adhan",onClick=function() if duaMp then pcall(function() local n=duaMp.getCurrentPosition()+seekSeconds*1000 duaMp.seekTo(math.min(n,duaMp.getDuration())) end) end end},
{Button,text="⏭",layout_weight=1,contentDescription="Next Adhan",onClick=function() if trackIndex<#AZAN_TRACKS then showAzanPlayer(trackIndex+1) end end}
},
{Button,id="btnAzanDownload",text=downloaded and "Delete Offline Copy" or "Download Adhan",layout_width=-1,layout_marginTop="16dp",backgroundColor=downloaded and "#C62828" or "#1976D2",textColor=-1,contentDescription=downloaded and "Delete downloaded Adhan" or "Download Adhan for offline"},
{Button,text="Set as city Adhan",layout_width=-1,layout_marginTop="8dp",backgroundColor="#00695C",textColor=-1,contentDescription="Set this Adhan as the selected city prayer-call audio",onClick=function()
prefs.edit().putInt("azanDefaultTrack",trackIndex).apply()
Toast.makeText(activity,"Selected for city prayer schedule.",1).show()
showAzanSchedule()
end},
{Button,text="Prayer Schedule",layout_width=-1,layout_marginTop="6dp",onClick=function() safeRun("showAzanSchedule", showAzanSchedule) end}
})
M.applyWallpaper(mainLayout,bgColor)
btnAzanDownload.onClick=function()
if File(path).exists() then
confirmDelete(path,function() showAzanPlayer(trackIndex) end)
else
local ok,err=pcall(function()
local req=DownloadManager.Request(Uri.parse(track.url))
req.setTitle(track.name) req.setDescription("Adhan audio for offline use")
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS,"Azan_Audio/"..File(path).getName())
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then Toast.makeText(activity,"Adhan download started; file is saved to Downloads/Azan_Audio.",1).show()
else showErrorDialog("Adhan Download Error",err) end
end
end
updateTask=Runnable({run=function()
if screen=="azanplayer" and duaMp then pcall(function()
local dur=duaMp.getDuration(); local pos=duaMp.getCurrentPosition()
if dur>0 then azanSeekBar.setMax(dur); azanSeekBar.setProgress(pos) end
local function tm(ms) local t=math.floor(ms/1000); return string.format("%02d:%02d",math.floor(t/60),t%60) end
azanCurrentTime.setText(tm(pos)); azanTotalTime.setText(tm(dur))
if duaMp.isPlaying() then btnAzanPlay.setText("⏸ Pause") end
end) end
if screen=="azanplayer" then handler.postDelayed(updateTask,1000) end
end})
handler.post(updateTask)
azanSeekBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(b,pos,fromUser) if fromUser and duaMp then pcall(function() duaMp.seekTo(pos) end) end end})
end
local AZAN_PRAYERS={{key="Fajr",label="Fajr",timeKey="pFajr"},{key="Dhuhr",label="Dhuhr",timeKey="pDhuhr"},{key="Asr",label="Asr",timeKey="pAsr"},{key="Maghrib",label="Maghrib",timeKey="pMaghrib"},{key="Isha",label="Isha",timeKey="pIsha"}}
local azanReceiverRegistered={}
M.azanAction = function(key) return "quran_majeed_city_azan_"..key end
M.registerCityAzanReceiver = function(key)
local action=M.azanAction(key)
if azanReceiverRegistered[action] then return end
local ok=pcall(function() activity.registerReceiver(IntentFilter(action)) end)
if ok then azanReceiverRegistered[action]=true end
end
function scheduleCityAzans()
local am=activity.getSystemService(Context.ALARM_SERVICE)
local now=os.time()
local flags=PendingIntent.FLAG_UPDATE_CURRENT
if Build.VERSION.SDK_INT>=23 then pcall(function() flags=flags+PendingIntent.FLAG_IMMUTABLE end) end
for n,item in ipairs(AZAN_PRAYERS) do
local action=M.azanAction(item.key)
M.registerCityAzanReceiver(item.key)
local intent=Intent(action)
intent.putExtra("prayer_name",item.label)
intent.putExtra("city_name",savedCity)
local pi=PendingIntent.getBroadcast(activity,7300+n,intent,flags)
pcall(function() am.cancel(pi) end)
if prefs.getBoolean("cityAzanOn_"..item.key,false) then
local clock=prefs.getString(item.timeKey,"00:00")
local hh,mm=clock:match("(%d+):(%d+)")
if hh and mm then
local cal=Calendar.getInstance(TimeZone.getTimeZone(savedPrayerTimezone))
cal.setTimeInMillis(now*1000)
cal.set(Calendar.HOUR_OF_DAY,tonumber(hh))
cal.set(Calendar.MINUTE,tonumber(mm))
cal.set(Calendar.SECOND,0)
cal.set(Calendar.MILLISECOND,0)
if cal.getTimeInMillis()<=now*1000 then cal.add(Calendar.DAY_OF_MONTH,1) end
local alarm=cal.getTimeInMillis()
local scheduled=false
if Build.VERSION.SDK_INT>=23 then
scheduled=pcall(function() am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,alarm,pi) end)
if not scheduled then pcall(function() am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,alarm,pi) end) end
else
pcall(function() am.set(AlarmManager.RTC_WAKEUP,alarm,pi) end)
end
end
end
end
end
function showAzanSchedule()
screen="azanschedule"
local bgColor,textColor=M.getThemeColors()
local root=LinearLayout(activity); root.setOrientation(LinearLayout.VERTICAL); root.setPadding(18,12,18,12); root.setBackgroundColor(Color.parseColor(bgColor))
local scroll=ScrollView(activity); local body=LinearLayout(activity); body.setOrientation(LinearLayout.VERTICAL); body.setPadding(10,10,10,10)
local head=TextView(activity); head.setText("City prayer Azan schedule"); head.setTextSize(21); head.setTypeface(Typeface.DEFAULT_BOLD); head.setTextColor(Color.parseColor(appColorStr)); body.addView(head)
local city=TextView(activity); city.setText("Location: "..savedCity..", "..savedCountry.." ("..savedPrayerTimezone..")   |   Times from prayer-time settings"); city.setTextSize(13); city.setTextColor(Color.parseColor(textColor)); body.addView(city)
local controls={}; local names={}
for i,t in ipairs(AZAN_TRACKS) do names[i]=t.name end
for _,pr in ipairs(AZAN_PRAYERS) do
local row=LinearLayout(activity); row.setOrientation(LinearLayout.VERTICAL); row.setPadding(8,10,8,10)
local cb=CheckBox(activity); cb.setText(pr.label.."  ("..to12Hour(prefs.getString(pr.timeKey,"00:00"))..")"); cb.setTextColor(Color.parseColor(textColor)); cb.setChecked(prefs.getBoolean("cityAzanOn_"..pr.key,false)); row.addView(cb)
local sp=Spinner(activity); sp.setAdapter(ArrayAdapter(activity,android.R.layout.simple_spinner_dropdown_item,names))
local selected=prefs.getInt("cityAzanTrack_"..pr.key,prefs.getInt("azanDefaultTrack",1)); sp.setSelection(math.max(0,math.min(#names,selected)-1)); row.addView(sp)
local rule=View(activity); rule.setBackgroundColor(0x22000000); local lp=LinearLayout.LayoutParams(-1,1); row.addView(rule,lp)
body.addView(row); controls[pr.key]={check=cb,spinner=sp,timeKey=pr.timeKey}
end
local note=TextView(activity); note.setText("Enable Alarms & reminders for precise alarms. If exact-alarm access is unavailable, Android may deliver an inexact alarm. This in-script schedule requires the host app to keep its registered receiver available; force-stop/reboot persistence depends on the host project manifest and boot receiver."); note.setTextSize(12); note.setTextColor(0xFF9E3A00); note.setPadding(4,12,4,12); body.addView(note)
scroll.addView(body); root.addView(scroll)
local notify=Button(activity); notify.setText("Allow notifications"); notify.setContentDescription("Grant notification permission for scheduled Azan alerts"); root.addView(notify)
local exact=Button(activity); exact.setText("Open exact alarm access settings"); exact.setContentDescription("Open Android Alarms and reminders access"); root.addView(exact)
local save=Button(activity); save.setText("Save and schedule next prayers"); save.setContentDescription("Save city prayer settings and schedule Azan notifications"); root.addView(save)
local play=Button(activity); play.setText("Open Adhan audio player"); root.addView(play)
local back=Button(activity); back.setText("Back"); root.addView(back)
activity.setContentView(root)
notify.setOnClickListener(View.OnClickListener{onClick=function()
pcall(function()
if Build.VERSION.SDK_INT>=33 and activity.checkSelfPermission("android.permission.POST_NOTIFICATIONS")~=0 then
local perms=luajava.newArray("java.lang.String",1); perms[0]="android.permission.POST_NOTIFICATIONS"; activity.requestPermissions(perms,2607)
else Toast.makeText(activity,"Notifications are already allowed (or not runtime-gated on this Android version).",1).show() end
end)
end})
exact.setOnClickListener(View.OnClickListener{onClick=function()
pcall(function()
local i=Intent("android.settings.REQUEST_SCHEDULE_EXACT_ALARM")
i.setData(Uri.parse("package:"..activity.getPackageName()))
activity.startActivity(i)
end)
end})
save.setOnClickListener(View.OnClickListener{onClick=function()
local ed=prefs.edit()
for _,pr in ipairs(AZAN_PRAYERS) do local c=controls[pr.key]; ed.putBoolean("cityAzanOn_"..pr.key,c.check.isChecked()); ed.putInt("cityAzanTrack_"..pr.key,c.spinner.getSelectedItemPosition()+1) end
ed.apply(); scheduleCityAzans()
Toast.makeText(activity,"City-wise Azan schedule saved for "..savedCity..".",1).show()
end})
play.setOnClickListener(View.OnClickListener{onClick=function() safeRun("showAzan", showAzan) end})
back.setOnClickListener(View.OnClickListener{onClick=function() safeRun("showAzan", showAzan) end})
end
showAzan = function()
screen = "azan"
M.stopPlayer()
local bgColor, textColor = M.getThemeColors()
local labels = {}
for i, track in ipairs(AZAN_TRACKS) do
local downloaded = File(M.getAzanLocalPath(i)).exists()
labels[i] = track.name .. (downloaded and "  [Offline]" or "  [Download available]")
end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text="Back", contentDescription="Back to More", onClick=function() safeRun("showMore", showMore) end},
{TextView, text="Adhan Audio", textSize="18sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="City: "..savedCity..", "..savedCountry..". Tap a recording to open the Quran-style player.", textSize="12sp", textColor=textColor, padding="10dp"},
{Button,text="Set city prayer schedule",layout_width=-1,layout_margin="8dp",backgroundColor="#1976D2",textColor=-1,contentDescription="Set automatic city-wise prayer Azan schedule",onClick=function() safeRun("showAzanSchedule", showAzanSchedule) end},
{ListView, id="azanList", layout_width=-1, layout_height=0, layout_weight=1},
{Button, text="Back to More", layout_width=-1, contentDescription="Back to More", onClick=function() safeRun("showMore", showMore) end}
})
M.applyWallpaper(mainLayout, bgColor)
azanList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, labels))
azanList.onItemClick = function(l, v, p, pos)
local i = pos + 1
local track = AZAN_TRACKS[i]
local path = M.getAzanLocalPath(i)
showAzanPlayer(i)
end
end
M.playDuaAtIndex = function(idx, refreshFn)
local list = duaListOverride or audioDuasCache
if idx < 1 or idx > #list then return end
duaPlayerIndex = idx
local d = list[idx]
M.playReliable(d.audio, M.getDuaAudioLocal(d), d.title, refreshFn, function()
if idx < #list then M.playDuaAtIndex(idx+1, refreshFn) elseif refreshFn then refreshFn() end
end)
end
function showDuaPlayer(idx)
screen = "duaplayer"
local list = duaListOverride or audioDuasCache
if idx < 1 or idx > #list then return end
duaPlayerIndex = idx
local d = list[idx]
local localPath = M.getDuaAudioLocal(d)
local isDownloaded = File(localPath).exists()
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center", backgroundColor=bgColor,
{TextView, text=(isDownloaded and "Offline Mode" or "Online Stream") .. " - " .. idx .. "/" .. #list, textSize="14sp", layout_marginBottom="10dp", textColor=appColorStr},
{TextView, text=d.title, textSize="24sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="8dp", textColor=appColorStr, gravity="center", contentDescription=d.title},
{TextView, text=(d.ar and d.ar ~= "" and d.ar or ""), textSize="18sp", layout_marginBottom="6dp", textColor=appColorStr, gravity="center"},
{TextView, text=d.ur or "", textSize="15sp", layout_marginBottom="8dp", textColor=textColor, gravity="center"},
{TextView, text=d.en or "", textSize="14sp", layout_marginBottom="8dp", textColor=textColor, gravity="center", contentDescription="English dua meaning or audio description"},
{TextView, text=d.en or "", textSize="14sp", layout_marginBottom="8dp", textColor=textColor, gravity="center", contentDescription="English meaning or audio description"},
{TextView, text=(d.tip and d.tip ~= "" and ("💡 " .. d.tip) or (d.cat and ("Category: " .. d.cat) or "")), textSize="12sp", textColor="#777777", layout_marginBottom="12dp", gravity="center"},
{SeekBar, id="skBar", layout_width=-1, layout_marginBottom="8dp"},
{LinearLayout, orientation=0, gravity="center_vertical", layout_width=-1, layout_marginBottom="10dp",
{TextView, text="Speed:", textSize="13sp", textColor=textColor, layout_marginRight="8dp"},
{Spinner, id="duaSpeedSpinner", layout_width=0, layout_weight=1}
},
{LinearLayout, orientation=0, gravity="center", layout_width=-1,
{Button, text="⏮", textSize="14sp", layout_weight=1, layout_margin="2dp", contentDescription="Previous", onClick=function() if duaPlayerIndex>1 then showDuaPlayer(duaPlayerIndex-1) end end},
{Button, text="⏪ "..seekSeconds.."s", textSize="16sp", layout_weight=1, layout_margin="2dp", contentDescription="Rewind", onClick=function() if duaMp then pcall(function() local n=duaMp.getCurrentPosition()-(seekSeconds*1000) if n<0 then n=0 end duaMp.seekTo(n) end) end end},
{Button, id="btnDuaPlayPause", text="⏸ " .. tr("Pause"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_weight=1.5, layout_margin="2dp", contentDescription="Play or Pause", onClick=function()
safeRun("toggleDuaPlayPause", function()
local now = os.time()
if now - (PS.duaLastToggle or 0) < 1 then return end
PS.duaLastToggle = now
local playing = false
pcall(function() if duaMp then playing = duaMp.isPlaying() end end)
if playing then
PS.duaWanted = false PS.duaState = "paused"
PS.duaGen = (PS.duaGen or 0) + 1
pcall(function() duaMp.pause() end)
pcall(function() duaMp.setWakeMode(activity, 0) end)
if V25.clipTask then pcall(function() handler.removeCallbacks(V25.clipTask) end) end
if btnDuaPlayPause then btnDuaPlayPause.setText("▶ " .. tr("Play")) end
elseif PS.duaWanted == true and duaMp ~= nil then
PS.duaWanted = false PS.duaState = "idle"
PS.duaGen = (PS.duaGen or 0) + 1
pcall(function() duaMp.reset() duaMp.release() end) duaMp = nil
if btnDuaPlayPause then btnDuaPlayPause.setText("▶ " .. tr("Play")) end
Toast.makeText(activity, "Streaming cancel ho gayi.", 0).show()
elseif PS.duaState == "paused" and duaMp ~= nil then
PS.duaWanted = true PS.duaState = "playing"
pcall(function() duaMp.setWakeMode(activity, PowerManager.PARTIAL_WAKE_LOCK) end)
pcall(function() duaMp.start() end)
if btnDuaPlayPause then btnDuaPlayPause.setText("⏸ " .. tr("Pause")) end
else
PS.duaWanted = true PS.duaState = "loading"
if btnDuaPlayPause then btnDuaPlayPause.setText("⏸ " .. tr("Pause")) end
M.playReliable(d.audio, localPath, d.title, nil, function()
if btnDuaPlayPause then btnDuaPlayPause.setText("▶ " .. tr("Play")) end
if duaPlayerIndex < #list then showDuaPlayer(duaPlayerIndex+1) end
end, d.startAt, d.endAt)
end
end)
end},
{Button, text=seekSeconds.."s ⏩", textSize="16sp", layout_weight=1, layout_margin="2dp", contentDescription="Fast Forward", onClick=function() if duaMp then pcall(function() local n=duaMp.getCurrentPosition()+(seekSeconds*1000) duaMp.seekTo(n) end) end end},
{Button, text="⏭", textSize="14sp", layout_weight=1, layout_margin="2dp", contentDescription="Next", onClick=function() if duaPlayerIndex<#list then showDuaPlayer(duaPlayerIndex+1) end end}
},
{LinearLayout, orientation=0, gravity="center", layout_width=-1, layout_marginTop="12dp",
{Button, id="btnListenFav", text="Favourite", textSize="14sp", layout_weight=1, layout_margin="2dp", contentDescription="Add or remove this track from Favourites"},
{Button, id="btnListenSleep", text="Sleep Timer", textSize="14sp", layout_weight=1, layout_margin="2dp", contentDescription="Change sleep timer"}
},
{Button, id="btnDuaDownload", text=isDownloaded and "🗑 Delete Offline" or "⬇️ Download", textSize="14sp", layout_width=-1, layout_marginTop="20dp", backgroundColor=isDownloaded and "#C62828" or "#1976D2", textColor=-1, contentDescription=isDownloaded and "Delete Offline Copy" or "Download"},
{LinearLayout, orientation=0, gravity="center", layout_marginTop="30dp", layout_width=-1,
{Button, text=tr("Back"), layout_weight=1, layout_marginRight="10dp", contentDescription="Back", onClick=function() safeRun("duaBack", (V25.duaBackFn or showDailyDuas)) end},
{Button, text="Exit App", layout_weight=1, backgroundColor="#C62828", textColor=-1, onClick=function() safeRun("exitApp", function() M.stopPlayer(function() pcall(function() if duaMp then duaMp.stop() duaMp.release() end end) duaMp = nil activity.finish() end) end) end}
}
})
M.applyWallpaper(mainLayout, bgColor)
do
local speedLabels = {"0.75x", "1.0x (Normal)", "1.25x", "1.5x", "2.0x"}
local speedValues = {0.75, 1.0, 1.25, 1.5, 2.0}
local speedIndex = 1
for i,v in ipairs(speedValues) do if math.abs(v - PS.speed) < 0.01 then speedIndex = i - 1 break end end
duaSpeedSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, speedLabels))
duaSpeedSpinner.setSelection(speedIndex)
duaSpeedSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id)
savePlaybackSpeed(speedValues[pos+1])
if duaMp then applyPlaybackSpeed(duaMp) end
end})
end
btnDuaDownload.onClick = function()
if d.live then Toast.makeText(activity, "Live radio cannot be downloaded. It plays online only.", 1).show() return end
if File(localPath).exists() then
confirmDelete(localPath, function() showDuaPlayer(duaPlayerIndex) end)
else
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(d.audio))
req.setTitle(d.title)
req.setDescription("Downloading dua audio...")
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationUri(Uri.fromFile(File(localPath)))
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if not ok then
showErrorDialog("Dua Download Error", err)
return
end
Toast.makeText(activity, "Download shuru - kuch dair baad Play dabayein (offline chalega).", 1).show()
end
end
if btnListenFav then
local function refreshFavBtn() btnListenFav.setText(V27.isFav(d) and "Remove Favourite" or "Add Favourite") end
refreshFavBtn()
btnListenFav.onClick = function() safeRun("toggleFav", function()
if d.listen then V27.toggleFav(d) refreshFavBtn()
else Toast.makeText(activity, "Favourites are for Listening Library tracks.", 0).show() end
end) end
end
if btnListenSleep then
btnListenSleep.setText(V27.sleepLabel())
btnListenSleep.onClick = function() safeRun("sleepCycle", function() btnListenSleep.setText(V27.cycleSleepTimer() and V27.sleepLabel() or V27.sleepLabel()) end) end
end
if d.live and btnDuaDownload then btnDuaDownload.setText("Live Stream - Download Not Available") end
local _resumeAt = d.startAt
if d.listen and V27.resumePosMs and V27.resumePosMs > 5000 then _resumeAt = V27.resumePosMs / 1000 end
V27.resumePosMs = 0
M.playReliable(d.audio, localPath, d.title, nil, function()
if btnDuaPlayPause then btnDuaPlayPause.setText("▶ " .. tr("Play")) end
if duaPlayerIndex < #list then showDuaPlayer(duaPlayerIndex+1) end
end, _resumeAt, d.endAt)
updateTask = Runnable({run = function()
if duaMp then pcall(function() if duaMp.isPlaying() then skBar.setMax(duaMp.getDuration()) skBar.setProgress(duaMp.getCurrentPosition())
if d.listen and not d.live then
V27.tick = (V27.tick or 0) + 1
if V27.tick % 5 == 0 then
prefs.edit().putString("listeningLastId", tostring(d.cacheKey or "")).putString("listeningLastTitle", tostring(d.title or "")).putInt("listeningLastPosMs", duaMp.getCurrentPosition()).apply()
end
end
end end) end
handler.postDelayed(updateTask, 1000)
end})
handler.post(updateTask)
skBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(s, p, f) if f and duaMp then pcall(function() duaMp.seekTo(p) end) end end})
end
function showDailyDuas()
screen = "dailyduas"
M.stopPlayer()
duaListOverride = nil
V25.duaBackFn = nil
local bgColor, textColor = M.getThemeColors()
local list = M.buildAudioDuasList()
local textDuas = {}
for _, d in ipairs(dailyDuas()) do if d.audio == "" then table.insert(textDuas, d) end end
local audioRows = {}
table.insert(audioRows, {TextView, text="🔊 Audio Duas (" .. #list .. ") - tap any dua to open", textSize="15sp", typeface=Typeface.DEFAULT_BOLD, textColor=-1, backgroundColor="#00897B", padding="8dp", contentDescription="Audio Duas category, " .. #list .. " duas. Tap a dua to open the full player"})
local audioCats = {} local audioCatItems = {}
for i, d in ipairs(list) do
if not audioCatItems[d.cat] then table.insert(audioCats, d.cat) audioCatItems[d.cat] = {} end
table.insert(audioCatItems[d.cat], i)
end
for _, cat in ipairs(audioCats) do
table.insert(audioRows, {TextView, text=cat .. " (" .. #audioCatItems[cat] .. ")", textSize="13sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, padding="6dp", contentDescription=cat .. " category, " .. #audioCatItems[cat] .. " audio duas"})
for _, i in ipairs(audioCatItems[cat]) do
local d = list[i]
table.insert(audioRows, {
Button, text=d.title, textSize="13sp", layout_width=-1, gravity="left|center_vertical", padding="12dp", layout_marginBottom="2dp", backgroundColor="#12000000", textColor=textColor, contentDescription="Audio dua: " .. d.title .. ". Tap to open player", onClick=function() showDuaPlayer(i) end
})
end
end
local textRows = {}
table.insert(textRows, {TextView, text="📝 Text Only Duas (" .. #textDuas .. ")", textSize="15sp", typeface=Typeface.DEFAULT_BOLD, textColor=-1, backgroundColor="#607D8B", padding="8dp", layout_marginTop="10dp", contentDescription="Text only duas category, " .. #textDuas .. " duas, no audio available"})
local cats = {} local catItems = {}
for _, d in ipairs(textDuas) do
if not catItems[d.cat] then table.insert(cats, d.cat) catItems[d.cat] = {} end
table.insert(catItems[d.cat], d)
end
for _, cat in ipairs(cats) do
table.insert(textRows, {TextView, text=cat, textSize="13sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, padding="6dp", contentDescription=cat .. " category"})
for _, d in ipairs(catItems[cat]) do
table.insert(textRows, {
LinearLayout, orientation=1, layout_width=-1, padding="12dp", layout_marginBottom="2dp", backgroundColor="#12000000",
{TextView, text=d.title, textSize="14sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, contentDescription="Text dua: " .. d.title .. ", no audio available"},
{TextView, text=d.ar, textSize="18sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor, gravity="right", layout_marginTop="4dp"},
{TextView, text=d.ur, textSize="14sp", textColor=textColor, gravity="right", layout_marginTop="2dp"},
{TextView, text=d.en or "", textSize="14sp", textColor=textColor, gravity="left", layout_marginTop="5dp", contentDescription="English translation or description"},
{TextView, text="💡 " .. d.tip, textSize="11sp", textColor="#777777", layout_marginTop="4dp"},
(d.link and d.link ~= "" and {Button, text="▶️ Online sunnein (source page)", textSize="12sp", layout_width=-1, layout_marginTop="6dp", backgroundColor="#00897B", textColor=-1, contentDescription="Online audio source page for " .. d.title, onClick=function() safeRun("Dua source page", M.openLinkAndClose, d.link) end} or {TextView, text="", textSize="1sp"})
})
end
end
local content = {LinearLayout, orientation=1, layout_width=-1, layout_height=-2}
for _, r in ipairs(audioRows) do table.insert(content, r) end
for _, r in ipairs(textRows) do table.insert(content, r) end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showHome", showHome) end},
{TextView, text=tr("Daily Masnoon Duas"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{LinearLayout, orientation=0, layout_width=-1, padding="8dp",
{Button, text="▶️ Full Audio (Vol 1: Hisnul Muslim CD1)", textSize="11sp", layout_weight=1, layout_marginRight="4dp", backgroundColor="#00897B", textColor=-1, contentDescription="Play full Hisnul Muslim recording, volume 1", onClick=function()
M.playReliable("https://archive.org/download/HisnulMuslimAudio/CD%201.mp3", duaAudioDir .. "hisnul_muslim_vol1.mp3", "Hisnul Muslim Vol 1", nil, nil)
end},
{Button, text="▶️ Full Audio (Vol 2: Hisnul Muslim CD2)", textSize="11sp", layout_weight=1, backgroundColor="#00897B", textColor=-1, contentDescription="Play full Hisnul Muslim recording, volume 2", onClick=function()
M.playReliable("https://archive.org/download/HisnulMuslimAudio/CD%202.mp3", duaAudioDir .. "hisnul_muslim_vol2.mp3", "Hisnul Muslim Vol 2", nil, nil)
end}
},
{TextView, text="⚠️ Vol 1/Vol 2 mein KAUN SI dua kis waqt aati hai iski official track-list kahin published nahi hai (yeh sirf 2 lambi recordings hain, alag-alag tracks nahi) - is liye neeche 'Audio Duas' list mein har dua alag se individually verified hai, wahi use karein agar specific dua sunni ho.", textSize="10sp", textColor="#C62828", padding="8dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1, content},
M.bottomTabs("duas")
})
M.applyWallpaper(mainLayout, bgColor)
end
function V25.kalimaHasAudio(d) return (d ~= nil and d.audio ~= nil and tostring(d.audio) ~= "") end
function V25.kalimaItems()
local out = {}
local ok, err = pcall(function()
for _, d in ipairs(dailyDuas()) do
if tostring(d.cat or "") == "6 Kalme / Iman / Namaz" then table.insert(out, d) end
end
end)
if not ok then showErrorDialog("6 Kalme list", err) end
return out
end
function V25.openKalimaItem(d)
if not d then return end
if V25.kalimaHasAudio(d) then
M.buildAudioDuasList()
for ai, ad in ipairs(audioDuasCache) do
if ad == d then showDuaPlayer(ai) return end
end
M.playReliable(d.audio, M.getDuaAudioLocal(d), tostring(d.title), nil, nil, d.startAt, d.endAt)
return
end
local body = ""
if d.ar and d.ar ~= "" then body = body .. d.ar .. "\n\n" end
if d.ur and d.ur ~= "" then body = body .. d.ur .. "\n\n" end
if d.en and d.en ~= "" then body = body .. d.en end
if d.tip and d.tip ~= "" then body = body .. "\n\n" .. d.tip end
local bld = AlertDialog.Builder(activity).setTitle(tostring(d.title)).setMessage(body)
if d.link and d.link ~= "" then
bld.setNeutralButton("Online sunnein", {onClick=function() safeRun("Open source page", M.openLinkAndClose, d.link) end})
end
bld.setPositiveButton("Copy", {onClick=function() V25.copyTextToClipboard(body) end})
bld.setNegativeButton("Cancel", nil)
bld.show()
end
function showKalimaImanScreen()
screen = "kalima"
safeRun("Stop previous player", M.stopPlayer)
local bgColor, textColor = M.getThemeColors()
local items = V25.kalimaItems()
local labels = {}
for _, d in ipairs(items) do
if V25.kalimaHasAudio(d) then
local tag = "   (online stream"
if d.startAt and d.startAt > 0 then tag = tag .. " - alag clip" end
table.insert(labels, "🔊 " .. tostring(d.title) .. tag .. ")")
else
table.insert(labels, "📝 " .. tostring(d.title) .. "   (text + online link)")
end
end
if #labels == 0 then table.insert(labels, "Koi item nahi mila - app dobara kholein") end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), contentDescription="Back to More menu", onClick=function() safeRun("Back to More", showMore) end},
{TextView, text="6 Kalme / Iman / Namaz", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="🔊 wale items Quran jaisa player kholte hain (online + download + offline). 📝 wale items ka verified direct MP3 nahi mila, is liye unka mukammal text + online source link diya gaya hai.", textSize="11sp", textColor="#777777", padding="8dp"},
{TextView, text="Neeche list mein se koi bhi item tap karein:", textSize="12sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, padding="8dp"},
{ListView, id="kalimaList", layout_width=-1, layout_height=-1}
})
M.applyWallpaper(mainLayout, bgColor)
kalimaList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, labels))
kalimaList.onItemClick = function(l, v, p, i)
local d = items[i+1]
safeRun("6 Kalme item: " .. tostring(labels[i+1]), V25.openKalimaItem, d)
end
end
function showPara()
screen = "para"
M.stopPlayer()
local bgColor, textColor = M.getThemeColors()
local items = {}
for i, n in ipairs(paraNames) do table.insert(items, n) end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#2E7D32", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), backgroundColor="#1B5E20", textColor=-1, onClick=function() safeRun("showMore", showMore) end},
{TextView, text="30 Para (Juz-wise)", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Har Para tap karein - us Juz ki Surahon ki list khulegi (play/download).", textSize="11sp", padding="8dp", textColor=textColor},
{ListView, id="paraList", layout_width=-1, layout_height=-1}
})
M.applyWallpaper(mainLayout, bgColor)
paraList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, items))
paraList.onItemClick = function(l, v, p, i) showParaSurahs(i+1) end
end
function showParaSurahs(paraNum)
screen = "parasurahs"
local bgColor, textColor = M.getThemeColors()
local startS = paraSurahStart[paraNum]
local endS = (paraNum < 30) and paraSurahStart[paraNum+1] or 114
local list = {}
for s = startS, endS do table.insert(list, s) end
if #list == 0 then list = {startS} end
local nextParaFirstSurah = (paraNum < 30) and paraSurahStart[paraNum+1] or 115
local nextParaFirstAyah = (paraNum < 30) and (paraFirstAyah[paraNum+1] or 1) or 1
local startAyahs = {}
local endAyahs = {}
local names = {}
for idx, s in ipairs(list) do
local sAyah = (idx == 1) and (paraFirstAyah[paraNum] or 1) or 1
local eAyah
if idx == #list and s == nextParaFirstSurah then
eAyah = nextParaFirstAyah - 1
else
eAyah = surahAyahCounts[s] or 1
end
startAyahs[idx] = sAyah
endAyahs[idx] = eAyah
if sAyah == 1 and eAyah == (surahAyahCounts[s] or 1) then
table.insert(names, surahNames[s])
else
table.insert(names, surahNames[s] .. " (Ayat " .. sAyah .. "-" .. eAyah .. ")")
end
end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#2E7D32", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), backgroundColor="#1B5E20", textColor=-1, onClick=function() safeRun("showPara", showPara) end},
{TextView, text="Para " .. paraNum, textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{ListView, id="psList", layout_width=-1, layout_height=-1}
})
M.applyWallpaper(mainLayout, bgColor)
psList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, names))
psList.onItemClick = function(l, v, p, i)
local idx = i + 1
if startAyahs[idx] > 1 then
showAyahByAyah(list[idx], startAyahs[idx])
else
showPlayer(list[idx])
end
end
end
function showNamesOfAllah()
screen = "names"
local bgColor, textColor = M.getThemeColors()
local listLayout = {LinearLayout, orientation=1, layout_width=-1, layout_height=-2, padding="15dp"}
for i, name in ipairs(asmaUlHusna) do
table.insert(listLayout, {
LinearLayout, orientation=1, layout_width=-1, layout_marginBottom="15dp", padding="15dp", backgroundColor="#1A000000",
{TextView, text=tostring(i) .. ". " .. name.ar, textSize="28sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, gravity="right"},
{TextView, text=name.ro, textSize="18sp", textColor=textColor, gravity="center_horizontal", layout_marginTop="5dp"},
{TextView, text=name.ur, textSize="16sp", textColor=textColor, gravity="right", layout_marginTop="5dp"}
})
end
local namesAudioUrls = { "https://archive.org/download/99-names-of-allah-asma-ul-husna/99%20names%20of%20Allah%20%20Asma%20Ul%20husna.mp3", "https://archive.org/download/AsmaulHusnaMP3/Asmaul%20Husna%20dan%20Artinya%20Asmaul%20Husna%20Mp3%20Asmaul%20Husna%20Beserta%20Artinya%2099%20Asmaul%20Husna%20Asma%20Ul%20Husna%2099%20Nama%20Allah%20TVRI%20Nasional%20Asma%20Ul%20Husna%20TV3%20Dzikir%20Ary%20Ginanjar%20Agustian%20Names%20of%20Allah%20sifat-sifat%20Allah%20pengertian%20asmaul%20husna.mp3", "https://archive.org/download/asma-ul-husna-99-names-of-allah/Asma_ul_Husna.mp3" }
local namesLocalPath = duaAudioDir .. "asma_ul_husna_full.mp3"
local namesDownloaded = File(namesLocalPath).exists()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor=appColorStr, layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text=tr("99 Names of Allah"), textSize="18sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{LinearLayout, orientation=0, layout_width=-1, layout_margin="10dp",
{Button, id="btnNamesPlayPause", text="▶️ Play Full Audio", textSize="13sp", layout_weight=1, layout_marginRight="4dp", backgroundColor="#8E24AA", textColor=-1},
{Button, id="btnNamesDownload", text=namesDownloaded and "🗑 Delete Offline" or "⬇️ Download", textSize="13sp", layout_weight=1, backgroundColor=namesDownloaded and "#C62828" or "#1976D2", textColor=-1}
},
{ScrollView, layout_width=-1, layout_height=-1,
listLayout
}
})
M.applyWallpaper(mainLayout, bgColor)
btnNamesPlayPause.onClick = function()
if duaMp then
pcall(function()
if duaMp.isPlaying() then
duaMp.pause()
btnNamesPlayPause.setText("▶️ Play Full Audio")
else
duaMp.start()
btnNamesPlayPause.setText("⏸ Pause")
end
end)
else
pcall(function() btnNamesPlayPause.setText("⏸ Pause") end)
M.playReliable(namesAudioUrls, namesLocalPath, "99 Names of Allah - Full Audio", nil, function()
pcall(function() btnNamesPlayPause.setText("▶️ Play Full Audio") end)
end)
end
end
btnNamesDownload.onClick = function()
if File(namesLocalPath).exists() then
confirmDelete(namesLocalPath, function() showNamesOfAllah() end)
else
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(namesAudioUrls[1]))
req.setTitle("99 Names of Allah - Full Audio")
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationUri(Uri.fromFile(File(namesLocalPath)))
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then
Toast.makeText(activity, "Download shuru ho gaya... khatam hote hi is screen par wapis aakar offline sunein.", 1).show()
else
showErrorDialog("99 Names Download Error", err)
end
end
end
end
function showAsmaNabi()
screen = "asmanabi"
local bgColor, textColor = M.getThemeColors()
local listLayout2 = {LinearLayout, orientation=1, layout_width=-1, layout_height=-2, padding="15dp"}
for i, name in ipairs(asmaNabi) do
table.insert(listLayout2, {
LinearLayout, orientation=1, layout_width=-1, layout_marginBottom="15dp", padding="15dp", backgroundColor="#1A000000",
{TextView, text=tostring(i) .. ". " .. name.ar, textSize="28sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, gravity="right", contentDescription="Name number " .. i},
{TextView, text=name.ro, textSize="18sp", textColor=textColor, gravity="center_horizontal", layout_marginTop="5dp"},
{TextView, text=name.ur, textSize="16sp", textColor=textColor, gravity="right", layout_marginTop="5dp"}
})
end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor=appColorStr, layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), contentDescription="Back to More", onClick=function() safeRun("showMore", showMore) end},
{TextView, text="Blessed Names of Prophet Muhammad", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{ScrollView, layout_width=-1, layout_height=-1,
listLayout2
}
})
M.applyWallpaper(mainLayout, bgColor)
end
function showProgressTracker()
screen = "progresstracker"
local bgColor, textColor = M.getThemeColors()
local rows = {}
local completedCount = 0
for i, name in ipairs(surahNames) do
local status = "Not started"
local statusColor = "#999999"
if completedSurahs[i] then
status = "Completed (full Surah listened)"
statusColor = "#2E7D32"
completedCount = completedCount + 1
elseif lastAyahProgress[i] then
status = "In progress - Ayat " .. lastAyahProgress[i] .. " / " .. (surahAyahCounts[i] or "?")
statusColor = "#FF8F00"
elseif lastRukuProgress[i] then
status = "In progress - Ruku " .. lastRukuProgress[i]
statusColor = "#FF8F00"
end
if status ~= "Not started" then
table.insert(rows, {
LinearLayout, orientation=1, layout_width=-1, padding="10dp", layout_marginBottom="2dp", backgroundColor="#12000000",
{TextView, text=i .. ". " .. name, textSize="14sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr},
{TextView, text=status, textSize="12sp", textColor=statusColor}
})
end
end
local content = {LinearLayout, orientation=1, layout_width=-1, layout_height=-2}
if #rows == 0 then
table.insert(content, {TextView, text="Koi Surah abhi shuru nahi ki. Kisi Surah, Ayat-ba-Ayat, ya Ruku mode ko use karein, progress yahan dikhegi.", textSize="13sp", textColor=textColor, padding="15dp"})
else
for _, r in ipairs(rows) do table.insert(content, r) end
end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor=appColorStr, layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text="Progress Tracker", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text=completedCount .. " / 114 Surah completed", textSize="13sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=-1, content}
})
M.applyWallpaper(mainLayout, bgColor)
end
function showStorageManager()
screen = "storagemanager"
local bgColor, textColor = M.getThemeColors()
local function dirSizeAndCount(dir)
local total = 0
local count = 0
pcall(function()
local f = File(dir)
if f.exists() and f.isDirectory() then
local files = f.listFiles()
if files then
for i=0, files.length-1 do
total = total + files[i].length()
count = count + 1
end
end
end
end)
return total, count
end
local surahBytes, surahCount = dirSizeAndCount(downloadDir)
local ayahBytes, ayahCount = dirSizeAndCount(ayahAudioDir)
local duaBytes, duaCount = dirSizeAndCount(duaAudioDir)
local totalMB = string.format("%.1f", (surahBytes + ayahBytes + duaBytes) / (1024*1024))
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor=appColorStr, layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text="Storage Manager", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{LinearLayout, orientation=1, padding="15dp",
{TextView, text="Total downloaded: " .. totalMB .. " MB", textSize="18sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_marginBottom="15dp"},
{TextView, text="Surahs (whole-Surah downloads): " .. string.format("%.1f", surahBytes/(1024*1024)) .. " MB (" .. surahCount .. " files)", textSize="14sp", textColor=textColor, layout_marginBottom="8dp"},
{TextView, text="Ayat-ba-Ayat / Ruku audio: " .. string.format("%.1f", ayahBytes/(1024*1024)) .. " MB (" .. ayahCount .. " files)", textSize="14sp", textColor=textColor, layout_marginBottom="8dp"},
{TextView, text="Duas audio: " .. string.format("%.1f", duaBytes/(1024*1024)) .. " MB (" .. duaCount .. " files)", textSize="14sp", textColor=textColor, layout_marginBottom="20dp"},
{Button, text="Clear All Downloads", textSize="14sp", backgroundColor="#C62828", textColor=-1, onClick=function()
AlertDialog.Builder(activity).setTitle("Clear All Downloads").setMessage("Yeh Surahs, Ayat-ba-Ayat/Ruku audio, aur Duas audio - sab downloaded files delete kar dega. Yaqeen hai?").setPositiveButton("Yes, Delete All", {onClick=function()
local function clearDir(dir)
pcall(function()
local f = File(dir)
if f.exists() and f.isDirectory() then
local files = f.listFiles()
if files then for i=0, files.length-1 do pcall(function() files[i].delete() end) end end
end
end)
end
clearDir(downloadDir) clearDir(ayahAudioDir) clearDir(duaAudioDir)
Toast.makeText(activity, "Saari downloads delete ho gayin.", 1).show()
showStorageManager()
end}).setNegativeButton("Cancel", nil).show()
end}
}
})
M.applyWallpaper(mainLayout, bgColor)
end
function showFullQuranScreen()
screen = "fullquranlist"
M.stopPlayer()
local bgColor, textColor = M.getThemeColors()
local names = {}
for i, v in ipairs(fullQuranVoices) do table.insert(names, v.name) end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#3E2723", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text="Poori Quran (Continuous)", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Yeh EK hi bari (kai ghante lambi) file hai - Surah-wise seek nahi hoti, sirf continuous sunein ya scrub karein. Reciter select karein:", textSize="12sp", textColor="#C62828", padding="10dp"},
{ListView, id="fqList", layout_width=-1, layout_height=0, layout_weight=1}
})
M.applyWallpaper(mainLayout, bgColor)
fqList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, names))
fqList.onItemClick = function(l, v, p, i) showFullQuranPlayer(i + 1) end
end
function showFullQuranPlayer(voiceIdx)
screen = "fullquranplayer"
local voice = fullQuranVoices[voiceIdx]
local localPath = M.getFullQuranLocal(voice)
local isDownloaded = File(localPath).exists()
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center", backgroundColor=bgColor,
{TextView, text=(isDownloaded and "Offline Mode" or "Online Stream"), textSize="14sp", layout_marginBottom="10dp", textColor=appColorStr},
{TextView, text=voice.name, textSize="18sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="10dp", textColor=appColorStr, gravity="center"},
{TextView, text="Bari file hai, load hone mein waqt lag sakta hai.", textSize="11sp", textColor="#777777", layout_marginBottom="20dp"},
{SeekBar, id="fqSeekBar", layout_width=-1, layout_marginBottom="10dp"},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="20dp",
{TextView, id="fqCurrentTxt", text="00:00", layout_weight=1, gravity="center"},
{TextView, id="fqTotalTxt", text="00:00", layout_weight=1, gravity="center"}
},
{Button, id="fqPlayPause", text="▶ " .. tr("Play"), textSize="18sp", typeface=Typeface.DEFAULT_BOLD, layout_width=-1, backgroundColor="#3E2723", textColor=-1},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginTop="10dp",
{Button, id="fqRwdBtn", text="⏪ "..seekSeconds.."s", textSize="14sp", layout_weight=1, layout_margin="2dp"},
{Button, id="fqFwdBtn", text=seekSeconds.."s ⏩", textSize="14sp", layout_weight=1, layout_margin="2dp"}
},
{Button, id="fqDownload", text=isDownloaded and "🗑 Delete Offline" or "⬇️ Download (bari file)", textSize="14sp", layout_width=-1, layout_marginTop="15dp", backgroundColor=isDownloaded and "#C62828" or "#1976D2", textColor=-1},
{Button, text=tr("Back"), layout_width=-1, layout_marginTop="20dp", onClick=function() safeRun("showFullQuranScreen", showFullQuranScreen) end}
})
M.applyWallpaper(mainLayout, bgColor)
fqPlayPause.onClick = function()
if duaMp then
pcall(function()
if duaMp.isPlaying() then
duaMp.pause()
fqPlayPause.setText("▶ " .. tr("Play"))
else
duaMp.start()
fqPlayPause.setText("⏸ " .. tr("Pause"))
end
end)
else
fqPlayPause.setText("Loading...")
M.playReliable(voice.url, localPath, voice.name, nil, nil)
end
end
fqRwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() - (seekSeconds*1000)
duaMp.seekTo(np > 0 and np or 0)
end) end
end
fqFwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() + (seekSeconds*1000)
if np < duaMp.getDuration() then duaMp.seekTo(np) end
end) end
end
fqDownload.onClick = function()
if File(localPath).exists() then
confirmDelete(localPath, function() showFullQuranPlayer(voiceIdx) end)
else
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(voice.url))
req.setTitle(voice.name)
req.setDescription("Poori Quran download ho rahi hai - bari file, waqt lagega...")
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationUri(Uri.fromFile(File(localPath)))
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then
Toast.makeText(activity, "Download shuru ho gaya - bari file hai, kaafi waqt lag sakta hai. Notification se progress dekhein.", 1).show()
else
showErrorDialog("Full Quran Download Error", err)
end
end
end
updateTask = Runnable({run = function()
if duaMp then pcall(function()
if duaMp.isPlaying() then
fqSeekBar.setMax(duaMp.getDuration())
fqSeekBar.setProgress(duaMp.getCurrentPosition())
fqCurrentTxt.setText(ft(duaMp.getCurrentPosition()))
fqTotalTxt.setText(ft(duaMp.getDuration()))
end
end) end
handler.postDelayed(updateTask, 1000)
end})
handler.post(updateTask)
fqSeekBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(s, p, f) if f and duaMp then pcall(function() duaMp.seekTo(p) end) end end})
end
function showHadithScreen()
screen = "hadithlist"
M.stopPlayer()
local bgColor, textColor = M.getThemeColors()
local names = {}
for _, b in ipairs(hadithBooks()) do table.insert(names, "Book " .. b.n .. ": " .. b.title) end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#4E342E", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text="Sahih Bukhari (English)", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="97 Kitab (Books) - koi bhi select karein", textSize="12sp", textColor="#777777", padding="8dp"},
{ListView, id="hadithList", layout_width=-1, layout_height=0, layout_weight=1}
})
M.applyWallpaper(mainLayout, bgColor)
hadithList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, names))
hadithList.onItemClick = function(l, v, p, i) showHadithPlayer(i + 1) end
end
function showHadithPlayer(bookIdx)
screen = "hadithplayer"
M.stopPlayer()
local b = hadithBooks()[bookIdx]
local localPath = M.getHadithLocal(b)
local playUrl = File(localPath).exists() and localPath or M.buildHadithUrl(b)
local isDownloaded = File(localPath).exists()
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center", backgroundColor=bgColor,
{TextView, text=(isDownloaded and "Offline Mode" or "Online Stream"), textSize="14sp", layout_marginBottom="10dp", textColor=appColorStr},
{TextView, text="Book " .. b.n .. ": " .. b.title, textSize="20sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="5dp", textColor=appColorStr, gravity="center"},
{TextView, text=b.range .. " of 7563", textSize="13sp", textColor=textColor, layout_marginBottom="20dp"},
{SeekBar, id="hdSeekBar", layout_width=-1, layout_marginBottom="10dp"},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="10dp",
{TextView, id="hdCurrentTxt", text="00:00", layout_weight=1, gravity="center"},
{TextView, id="hdTotalTxt", text="00:00", layout_weight=1, gravity="center"}
},
{LinearLayout, orientation=0, gravity="center", layout_width=-1,
{Button, id="hdPrevBtn", text="⏮", textSize="14sp", layout_weight=1, layout_margin="2dp"},
{Button, id="hdRwdBtn", text="⏪ "..seekSeconds.."s", textSize="16sp", layout_weight=1, layout_margin="2dp"},
{Button, id="hdPlayPause", text="▶ " .. tr("Play"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_weight=1.5, layout_margin="2dp"},
{Button, id="hdFwdBtn", text=seekSeconds.."s ⏩", textSize="16sp", layout_weight=1, layout_margin="2dp"},
{Button, id="hdNextBtn", text="⏭", textSize="14sp", layout_weight=1, layout_margin="2dp"}
},
{Button, id="hdDownload", text=isDownloaded and "🗑 Delete Offline" or "⬇️ Download", textSize="14sp", layout_width=-1, layout_marginTop="20dp", backgroundColor=isDownloaded and "#C62828" or "#1976D2", textColor=-1},
{LinearLayout, orientation=0, gravity="center", layout_marginTop="30dp", layout_width=-1,
{Button, text="Book List", layout_weight=1, layout_marginRight="10dp", onClick=function() safeRun("showHadithScreen", showHadithScreen) end},
{Button, text="Exit App", layout_weight=1, backgroundColor="#C62828", textColor=-1, onClick=function() activity.finish() end}
}
})
M.applyWallpaper(mainLayout, bgColor)
hdPrevBtn.onClick = function() if bookIdx > 1 then showHadithPlayer(bookIdx - 1) end end
hdNextBtn.onClick = function() if bookIdx < #hadithBooks() then showHadithPlayer(bookIdx + 1) end end
hdRwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() - (seekSeconds*1000)
duaMp.seekTo(np > 0 and np or 0)
end) end
end
hdFwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() + (seekSeconds*1000)
if np < duaMp.getDuration() then duaMp.seekTo(np) end
end) end
end
hdPlayPause.onClick = function()
if duaMp then
pcall(function()
if duaMp.isPlaying() then
duaMp.pause()
hdPlayPause.setText("▶ " .. tr("Play"))
else
duaMp.start()
hdPlayPause.setText("⏸ " .. tr("Pause"))
end
end)
else
hdPlayPause.setText("Loading...")
M.playReliable(playUrl, localPath, "Bukhari Book " .. b.n, nil, function()
pcall(function() hdPlayPause.setText("▶ " .. tr("Play")) end)
if bookIdx < #hadithBooks() then showHadithPlayer(bookIdx + 1) end
end)
end
end
hdDownload.onClick = function()
if File(localPath).exists() then
confirmDelete(localPath, function() showHadithPlayer(bookIdx) end)
else
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(M.buildHadithUrl(b)))
req.setTitle("Bukhari Book " .. b.n .. ": " .. b.title)
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationUri(Uri.fromFile(File(localPath)))
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then
Toast.makeText(activity, "Download shuru ho gaya...", 1).show()
else
showErrorDialog("Hadith Download Error", err)
end
end
end
updateTask = Runnable({run = function()
if duaMp then pcall(function()
if duaMp.isPlaying() then
hdSeekBar.setMax(duaMp.getDuration())
hdSeekBar.setProgress(duaMp.getCurrentPosition())
hdCurrentTxt.setText(ft(duaMp.getCurrentPosition()))
hdTotalTxt.setText(ft(duaMp.getDuration()))
end
end) end
handler.postDelayed(updateTask, 1000)
end})
handler.post(updateTask)
hdSeekBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(s, p, f) if f and duaMp then pcall(function() duaMp.seekTo(p) end) end end})
end
function showIsrarTafseerScreen()
screen = "israrlist"
M.stopPlayer()
local bgColor, textColor = M.getThemeColors()
local names = {}
for _, t in ipairs(M.israrTafseerFiles()) do table.insert(names, t.n == 0 and t.title or ("Surah " .. t.n .. ": " .. t.title)) end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#5D4037", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text="Tafseer-e-Quran (Dr. Israr Ahmad)", textSize="15sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Bayan-ul-Quran - Introduction + 114 Surah, Urdu mein", textSize="12sp", textColor="#777777", padding="8dp"},
{ListView, id="israrList", layout_width=-1, layout_height=0, layout_weight=1}
})
M.applyWallpaper(mainLayout, bgColor)
israrList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, names))
israrList.onItemClick = function(l, v, p, i) showIsrarTafseerPlayer(i + 1) end
end
function showIsrarTafseerPlayer(idx)
screen = "israrplayer"
M.stopPlayer()
local t = M.israrTafseerFiles()[idx]
local localPath = M.getIsrarTafseerLocal(t)
local playUrl = File(localPath).exists() and localPath or M.buildIsrarTafseerUrl(t)
local isDownloaded = File(localPath).exists()
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center", backgroundColor=bgColor,
{TextView, text=(isDownloaded and "Offline Mode" or "Online Stream"), textSize="14sp", layout_marginBottom="10dp", textColor=appColorStr},
{TextView, text=t.n == 0 and t.title or ("Surah " .. t.n .. ": " .. t.title), textSize="18sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="20dp", textColor=appColorStr, gravity="center"},
{SeekBar, id="izSeekBar", layout_width=-1, layout_marginBottom="10dp"},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="10dp",
{TextView, id="izCurrentTxt", text="00:00", layout_weight=1, gravity="center"},
{TextView, id="izTotalTxt", text="00:00", layout_weight=1, gravity="center"}
},
{LinearLayout, orientation=0, gravity="center", layout_width=-1,
{Button, id="izPrevBtn", text="⏮", textSize="14sp", layout_weight=1, layout_margin="2dp"},
{Button, id="izRwdBtn", text="⏪ "..seekSeconds.."s", textSize="16sp", layout_weight=1, layout_margin="2dp"},
{Button, id="izPlayPause", text="▶ " .. tr("Play"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_weight=1.5, layout_margin="2dp"},
{Button, id="izFwdBtn", text=seekSeconds.."s ⏩", textSize="16sp", layout_weight=1, layout_margin="2dp"},
{Button, id="izNextBtn", text="⏭", textSize="14sp", layout_weight=1, layout_margin="2dp"}
},
{Button, id="izDownload", text=isDownloaded and "🗑 Delete Offline" or "⬇️ Download", textSize="14sp", layout_width=-1, layout_marginTop="20dp", backgroundColor=isDownloaded and "#C62828" or "#1976D2", textColor=-1},
{LinearLayout, orientation=0, gravity="center", layout_marginTop="30dp", layout_width=-1,
{Button, text="List", layout_weight=1, layout_marginRight="10dp", onClick=function() safeRun("showIsrarTafseerScreen", showIsrarTafseerScreen) end},
{Button, text="Exit App", layout_weight=1, backgroundColor="#C62828", textColor=-1, onClick=function() activity.finish() end}
}
})
M.applyWallpaper(mainLayout, bgColor)
izPrevBtn.onClick = function() if idx > 1 then showIsrarTafseerPlayer(idx - 1) end end
izNextBtn.onClick = function() if idx < #M.israrTafseerFiles() then showIsrarTafseerPlayer(idx + 1) end end
izRwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() - (seekSeconds*1000)
duaMp.seekTo(np > 0 and np or 0)
end) end
end
izFwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() + (seekSeconds*1000)
if np < duaMp.getDuration() then duaMp.seekTo(np) end
end) end
end
izPlayPause.onClick = function()
if duaMp then
pcall(function()
if duaMp.isPlaying() then
duaMp.pause()
izPlayPause.setText("▶ " .. tr("Play"))
else
duaMp.start()
izPlayPause.setText("⏸ " .. tr("Pause"))
end
end)
else
izPlayPause.setText("Loading...")
M.playReliable(playUrl, localPath, t.title, nil, function()
pcall(function() izPlayPause.setText("▶ " .. tr("Play")) end)
if idx < #M.israrTafseerFiles() then showIsrarTafseerPlayer(idx + 1) end
end)
end
end
izDownload.onClick = function()
if File(localPath).exists() then
confirmDelete(localPath, function() showIsrarTafseerPlayer(idx) end)
else
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(M.buildIsrarTafseerUrl(t)))
req.setTitle(t.title)
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationUri(Uri.fromFile(File(localPath)))
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then
Toast.makeText(activity, "Download shuru ho gaya...", 1).show()
else
showErrorDialog("Tafseer Download Error", err)
end
end
end
updateTask = Runnable({run = function()
if duaMp then pcall(function()
if duaMp.isPlaying() then
izSeekBar.setMax(duaMp.getDuration())
izSeekBar.setProgress(duaMp.getCurrentPosition())
izCurrentTxt.setText(ft(duaMp.getCurrentPosition()))
izTotalTxt.setText(ft(duaMp.getDuration()))
end
end) end
handler.postDelayed(updateTask, 1000)
end})
handler.post(updateTask)
izSeekBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(s, p, f) if f and duaMp then pcall(function() duaMp.seekTo(p) end) end end})
end
function showNawawiScreen()
screen = "nawawilist"
M.stopPlayer()
local bgColor, textColor = M.getThemeColors()
local names = {}
for i = 1, 40 do table.insert(names, "Hadith " .. i) end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#3E2723", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text="40 Hadith (Imam An-Nawawi)", textSize="15sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Mukhtasar, mash-hoor 40 Ahadith ka majmua", textSize="12sp", textColor="#777777", padding="8dp"},
{ListView, id="nawawiList", layout_width=-1, layout_height=0, layout_weight=1}
})
M.applyWallpaper(mainLayout, bgColor)
nawawiList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, names))
nawawiList.onItemClick = function(l, v, p, i) showNawawiPlayer(i + 1) end
end
function showNawawiPlayer(n)
screen = "nawawiplayer"
M.stopPlayer()
local localPath = M.getNawawiLocal(n)
local playUrl = File(localPath).exists() and localPath or M.buildNawawiUrl(n)
local isDownloaded = File(localPath).exists()
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center", backgroundColor=bgColor,
{TextView, text=(isDownloaded and "Offline Mode" or "Online Stream"), textSize="14sp", layout_marginBottom="10dp", textColor=appColorStr},
{TextView, text="Hadith " .. n .. " of 40", textSize="20sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="20dp", textColor=appColorStr, gravity="center"},
{SeekBar, id="nwSeekBar", layout_width=-1, layout_marginBottom="10dp"},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="10dp",
{TextView, id="nwCurrentTxt", text="00:00", layout_weight=1, gravity="center"},
{TextView, id="nwTotalTxt", text="00:00", layout_weight=1, gravity="center"}
},
{LinearLayout, orientation=0, gravity="center", layout_width=-1,
{Button, id="nwPrevBtn", text="⏮", textSize="14sp", layout_weight=1, layout_margin="2dp"},
{Button, id="nwRwdBtn", text="⏪ "..seekSeconds.."s", textSize="16sp", layout_weight=1, layout_margin="2dp"},
{Button, id="nwPlayPause", text="▶ " .. tr("Play"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_weight=1.5, layout_margin="2dp"},
{Button, id="nwFwdBtn", text=seekSeconds.."s ⏩", textSize="16sp", layout_weight=1, layout_margin="2dp"},
{Button, id="nwNextBtn", text="⏭", textSize="14sp", layout_weight=1, layout_margin="2dp"}
},
{Button, id="nwDownload", text=isDownloaded and "🗑 Delete Offline" or "⬇️ Download", textSize="14sp", layout_width=-1, layout_marginTop="20dp", backgroundColor=isDownloaded and "#C62828" or "#1976D2", textColor=-1},
{LinearLayout, orientation=0, gravity="center", layout_marginTop="30dp", layout_width=-1,
{Button, text="List", layout_weight=1, layout_marginRight="10dp", onClick=function() safeRun("showNawawiScreen", showNawawiScreen) end},
{Button, text="Exit App", layout_weight=1, backgroundColor="#C62828", textColor=-1, onClick=function() activity.finish() end}
}
})
M.applyWallpaper(mainLayout, bgColor)
nwPrevBtn.onClick = function() if n > 1 then showNawawiPlayer(n - 1) end end
nwNextBtn.onClick = function() if n < 40 then showNawawiPlayer(n + 1) end end
nwRwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() - (seekSeconds*1000)
duaMp.seekTo(np > 0 and np or 0)
end) end
end
nwFwdBtn.onClick = function()
if duaMp then pcall(function()
local np = duaMp.getCurrentPosition() + (seekSeconds*1000)
if np < duaMp.getDuration() then duaMp.seekTo(np) end
end) end
end
nwPlayPause.onClick = function()
if duaMp then
pcall(function()
if duaMp.isPlaying() then
duaMp.pause()
nwPlayPause.setText("▶ " .. tr("Play"))
else
duaMp.start()
nwPlayPause.setText("⏸ " .. tr("Pause"))
end
end)
else
nwPlayPause.setText("Loading...")
M.playReliable(playUrl, localPath, "Hadith " .. n, nil, function()
pcall(function() nwPlayPause.setText("▶ " .. tr("Play")) end)
if n < 40 then showNawawiPlayer(n + 1) end
end)
end
end
nwDownload.onClick = function()
if File(localPath).exists() then
confirmDelete(localPath, function() showNawawiPlayer(n) end)
else
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(M.buildNawawiUrl(n)))
req.setTitle("Hadith " .. n)
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationUri(Uri.fromFile(File(localPath)))
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then
Toast.makeText(activity, "Download shuru ho gaya...", 1).show()
else
showErrorDialog("Hadith Download Error", err)
end
end
end
updateTask = Runnable({run = function()
if duaMp then pcall(function()
if duaMp.isPlaying() then
nwSeekBar.setMax(duaMp.getDuration())
nwSeekBar.setProgress(duaMp.getCurrentPosition())
nwCurrentTxt.setText(ft(duaMp.getCurrentPosition()))
nwTotalTxt.setText(ft(duaMp.getDuration()))
end
end) end
handler.postDelayed(updateTask, 1000)
end})
handler.post(updateTask)
nwSeekBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(s, p, f) if f and duaMp then pcall(function() duaMp.seekTo(p) end) end end})
end

V27.favSet = function()
local set = {}
for id in tostring(prefs.getString("listeningFavourites", "")):gmatch("([^,]+)") do set[id] = true end
return set
end
V27.isFav = function(d) return d and d.cacheKey and V27.favSet()[d.cacheKey] == true end
V27.toggleFav = function(d)
if not d or not d.cacheKey then return false end
local set = V27.favSet()
if set[d.cacheKey] then set[d.cacheKey] = nil else set[d.cacheKey] = true end
local arr = {}
for k in pairs(set) do arr[#arr + 1] = k end
prefs.edit().putString("listeningFavourites", table.concat(arr, ",")).apply()
local now = set[d.cacheKey] == true
Toast.makeText(activity, now and "Added to Favourites" or "Removed from Favourites", 0).show()
return now
end
-- v3.2.9 hang fix: Listening Library LAZY hai.
-- Pehle categories screen khulte hi 21 data files (219 KB, 973 tracks)
-- main thread par read+parse hoti theen, aur saath hi background refresh
-- thread 33 files (1.15 MB) Lua mein execute karke UI thread ko rok
-- deta tha. Phone par "Jieshuo not responding / close app" aata tha.
-- Ab: categories screen foran khulti hai (counts code mein likhe hain,
-- koi file nahi parhi jati). Ek category par tap ho to sirf usi ek
-- file ko load kiya jata hai, pehle "Loading" screen dikha kar, aur
-- track rows 25-25 ke hisso mein banti hain taake TalkBack/UI ruke nahi.
V27.loadToken = 0
V27.loadCat = function(slug)
local data = V25.loadData("listening-" .. slug .. ".txt")
if type(data) ~= "table" or type(data.tracks) ~= "table" then return nil end
for _, t in ipairs(data.tracks) do t.listen = true t.cat = data.name or slug t.en = data.name or slug if slug == "tilawat-radio" then t.live = true end end
return data
end
-- Sirf EK category file background mein download karo (network background
-- thread mein, Lua parse nahi), phir main thread par callback.
V27.fetchCat = function(slug, doneFn)
local name = "listening-" .. slug .. ".txt"
local cachePath = V25.dataCacheDir .. name
pcall(function()
Thread(Runnable{run=function()
pcall(function() Thread.currentThread():setPriority(Thread.MIN_PRIORITY) end)
local _okdl = false
pcall(function()
local conn = URL(V25.DATA_BASE .. name).openConnection()
conn.setConnectTimeout(5000) conn.setReadTimeout(10000)
local reader = BufferedReader(InputStreamReader(conn.getInputStream(), "UTF-8"))
local parts = {} local line = reader.readLine()
while line ~= nil do parts[#parts + 1] = line line = reader.readLine() end
reader.close()
local txt = table.concat(parts, "\n")
if #txt > 100 and txt:find("return", 1, true) then
pcall(function() if not File(V25.dataCacheDir).exists() then File(V25.dataCacheDir).mkdirs() end end)
local tmpPath = cachePath .. ".cat.tmp"
local f = io.open(tmpPath, "w")
if f then f:write(txt) f:close() File(tmpPath).renameTo(File(cachePath)) _okdl = true end
end
end)
handler.post(Runnable{run=function() pcall(function() doneFn(_okdl) end) end})
end}).start()
end)
end
function showListeningLoading(title, msg)
screen = "listeningloading"
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text="< Back", contentDescription="Back to Listening Library", onClick=function() V27.loadToken = V27.loadToken + 1 safeRun("backListening", showListeningLibrary) end},
{TextView, text=title, textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1, contentDescription=title}
},
{TextView, id="listenLoadTxt", text=msg, textSize="15sp", textColor=textColor, padding="16dp", contentDescription=msg}
})
M.applyWallpaper(mainLayout, bgColor)
end
function showListeningTracks(title, tracks, backFn)
screen = "listeningtracks"
M.stopPlayer()
duaListOverride = tracks
V25.duaBackFn = backFn
V27.loadToken = V27.loadToken + 1
local myToken = V27.loadToken
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text="< Back", contentDescription="Back to Listening Library", onClick=function() V27.loadToken = V27.loadToken + 1 safeRun("backListening", backFn) end},
{TextView, text=title, textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1, contentDescription=title}
},
{TextView, text=tostring(#tracks) .. " tracks. Tap a track to play. Player has download for offline, favourite and sleep timer.", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="listenBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
if #tracks == 0 then
V25.uiRow(listenBox, "No tracks yet. Turn internet on and open again. Data is downloading.", "Tap to go back", backFn)
return
end
-- Rows 25-25 ke hisso mein: bari category (150-158 tracks) ek saath
-- banane se bhi UI rukta tha.
local favs = V27.favSet()
local idx = 1
local function addBatch()
if V27.loadToken ~= myToken then return end
pcall(function()
local upto = math.min(idx + 24, #tracks)
while idx <= upto do
local i, t = idx, tracks[idx]
local star = favs[t.cacheKey] and "Favourite. " or ""
V25.uiRow(listenBox, tostring(i) .. ". " .. tostring(t.title), star .. "Track " .. i .. " of " .. #tracks .. ". Tap to play",
(function(ix) return function() safeRun("playListening", function() showDuaPlayer(ix) end) end end)(i))
idx = idx + 1
end
end)
if idx <= #tracks and V27.loadToken == myToken then
handler.postDelayed(Runnable{run=addBatch}, 30)
end
end
handler.postDelayed(Runnable{run=addBatch}, 30)
end)
if not ok then showErrorDialog("Listening Library error", err) end
end
-- Ek category kholo: pehle Loading screen, phir ek file load.
-- Cache na ho to sirf wohi file download, phir kholo.
function openListeningCategory(slug, label)
V27.loadToken = V27.loadToken + 1
local myToken = V27.loadToken
showListeningLoading(label, "Loading, please wait. " .. label)
handler.postDelayed(Runnable{run=function()
if V27.loadToken ~= myToken then return end
local data = nil
pcall(function() data = V27.loadCat(slug) end)
if data then
showListeningTracks(data.name or label, data.tracks, showListeningLibrary)
return
end
pcall(function() listenLoadTxt.setText("Downloading, please wait. Keep internet on. " .. label) end)
V27.fetchCat(slug, function(_okdl)
if V27.loadToken ~= myToken then return end
V25._dataCache["listening-" .. slug .. ".txt"] = nil
local d2 = nil
pcall(function() d2 = V27.loadCat(slug) end)
if d2 then
showListeningTracks(d2.name or label, d2.tracks, showListeningLibrary)
else
showListeningTracks(label, {}, showListeningLibrary)
end
end)
end}, 60)
end
-- Favourites: 21 categories ek ek karke, har ek ke baad UI ko saans.
function openListeningFavourites()
V27.loadToken = V27.loadToken + 1
local myToken = V27.loadToken
showListeningLoading("My Favourites", "Loading, please wait. My Favourites")
local favs = V27.favSet()
local tracks = {}
local ci = 1
local function step()
if V27.loadToken ~= myToken then return end
if ci > #V27.cats then
showListeningTracks("My Favourites", tracks, showListeningLibrary)
return
end
local c = V27.cats[ci] ci = ci + 1
pcall(function()
local data = V27.loadCat(c[1])
if data then for _, t in ipairs(data.tracks) do if favs[t.cacheKey] then tracks[#tracks + 1] = t end end end
end)
handler.postDelayed(Runnable{run=step}, 20)
end
handler.postDelayed(Runnable{run=step}, 60)
end
function showListeningLibrary()
screen = "listening"
M.stopPlayer()
duaListOverride = nil
V25.duaBackFn = nil
V27.loadToken = V27.loadToken + 1
-- v3.2.9: yahan koi file load nahi, koi background refresh shuru nahi.
-- Categories foran dikhti hain.
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text="< More", contentDescription="Back to More menu", onClick=function() safeRun("backMoreListen", showMore) end},
{TextView, text="Listening Library", textSize="17sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1, contentDescription="Listening Library, 21 categories"}
},
{TextView, text="Seerat, Sahaba stories, kids stories, Hamd, Manqabat, Ramzan and Karbala bayanat, women bayanat, Islamic quiz, Friday khutba, Qawwali, Sufi kalam, Azaan, Ruqyah and live Tilawat radio. Keep internet on the first time.", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="listenBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
local lastTitle = prefs.getString("listeningLastTitle", "")
if lastTitle ~= "" then
V25.uiRow(listenBox, "Continue Listening: " .. lastTitle, "Tap to continue where you left", function()
-- Sirf wohi ek category load karo jis ka track hai (cacheKey se slug).
local lastId = prefs.getString("listeningLastId", "")
local slug = tostring(lastId):match("^listen_(.+)_%d+$")
local label = "Continue Listening"
for _, c in ipairs(V27.cats) do if c[1] == slug then label = c[2] end end
if not slug then
Toast.makeText(activity, "Continue track not found yet. Turn internet on and open again.", 1).show()
return
end
V27.loadToken = V27.loadToken + 1
local myToken = V27.loadToken
showListeningLoading(label, "Loading, please wait. Continue Listening")
handler.postDelayed(Runnable{run=function()
if V27.loadToken ~= myToken then return end
local data = nil
pcall(function() data = V27.loadCat(slug) end)
if data then
for i, t in ipairs(data.tracks) do
if t.cacheKey == lastId then
duaListOverride = data.tracks
V25.duaBackFn = showListeningLibrary
V27.resumePosMs = prefs.getInt("listeningLastPosMs", 0)
showDuaPlayer(i)
return
end
end
end
Toast.makeText(activity, "Continue track not found yet. Turn internet on and open again.", 1).show()
showListeningLibrary()
end}, 60)
end)
end
V25.uiRow(listenBox, "My Favourites", "Your favourite naat, bayan and listening tracks", function()
safeRun("openFavourites", openListeningFavourites)
end)
V25.uiRow(listenBox, V27.sleepLabel(), "Tap to change sleep timer. Playback will pause automatically.", function()
V27.cycleSleepTimer()
showListeningLibrary()
end)
for _, c in ipairs(V27.cats) do
local slug, label, cnt = c[1], c[2], c[3]
V25.uiRow(listenBox, label, tostring(cnt or "") .. " tracks. Tap to open", function()
safeRun("openCategory", function() openListeningCategory(slug, label) end)
end)
end
end)
if not ok then showErrorDialog("Listening Library error", err) end
end
function showMore()
screen = "more"
local bgColor, textColor = M.getThemeColors()
local _tools = V25.loadData("tools.txt") or {}
local _menu = _tools.moreMenu or {
{label="30 Para", action="showPara", textSize="18sp", color="#2E7D32"},
{label="Digital Tasbeeh", action="showTasbeeh", textSize="18sp", color="#00796B"},
{label="Menu", action="showSettings", textSize="18sp", color=""},
}
local _actions = {
showPara=function() showPara() end, showTasbeeh=function() showTasbeeh() end,
showBookmarksScreen=function() showBookmarksScreen() end, showNamesOfAllah=function() showNamesOfAllah() end,
showAsmaNabi=function() showAsmaNabi() end, showFullQuranScreen=function() showFullQuranScreen() end,
showHadithScreen=function() showHadithScreen() end, showIsrarTafseerScreen=function() showIsrarTafseerScreen() end,
showNawawiScreen=function() showNawawiScreen() end, showAzan=function() showAzan() end,
showKalimaImanScreen=function() showKalimaImanScreen() end, showUrduBooks=function() showUrduBooks() end,
showNaats=function() showBookCatScreen("naat") end, showBayanat=function() showBookCatScreen("bayan") end,
showAdvancedSearch=function() showAdvancedSearch() end, showSettings=function() showSettings() end, showListeningLibrary=function() showListeningLibrary() end,
}
local _hasListening = false
for _, _it in ipairs(_menu) do if _it.action == "showListeningLibrary" then _hasListening = true end end
if not _hasListening then table.insert(_menu, 1, {label="Listening Library - Seerat, Hamd, Qawwali, Live Radio", action="showListeningLibrary", textSize="16sp", color="#00695C", description="Listening Library, 21 categories"}) end
local _children = {{TextView, text="More", textSize="24sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="20dp", textColor=appColorStr}}
for _, _it in ipairs(_menu) do
local _act = _actions[_it.action]
if _act then
local _btn = {Button, text=_it.label, textSize=_it.textSize or "18sp", layout_width=-1, layout_marginBottom="15dp", textColor=-1, onClick=function() safeRun(_it.action, _act) end}
if _it.color and _it.color ~= "" then _btn.backgroundColor = _it.color end
if _it.description and _it.description ~= "" then _btn.contentDescription = _it.description end
table.insert(_children, _btn)
end
end
local _inner = {LinearLayout, orientation=1, padding="20dp", layout_width=-1, layout_height=-2}
for _, _c in ipairs(_children) do table.insert(_inner, _c) end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1, _inner},
M.moreSubTabs("")
})
M.applyWallpaper(mainLayout, bgColor)
end
function showTasbeeh()
screen = "tasbeeh"
local targets = {33, 34, 99, 100, 1000, 5000, 10000, 100000, 9999999}
local targetLabels = {"Target: 33", "Target: 34", "Target: 99", "Target: 100", "Target: 1,000", "Target: 5,000", "Target: 10,000", "Target: 100,000", "Unlimited (No Limit)"}
local targetIndex = 0
for i,v in ipairs(targets) do if v == tasbeehTarget then targetIndex = i - 1 break end end
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
ScrollView, layout_width=-1, layout_height=-1, fillViewport=true, backgroundColor=bgColor,
{LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center_horizontal",
{LinearLayout, orientation=0, layout_width=-1, gravity="center_vertical", layout_marginBottom="10dp",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{TextView, text=tr("Digital Tasbeeh"), textSize="22sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="15dp", textColor=textColor}
},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="15dp", padding="10dp", backgroundColor="#1A000000",
{TextView, text="🌟 " .. tr("Lifetime Zikr:"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_weight=1},
{TextView, id="txtLifetime", text=tostring(lifetimeZikrTotal), textSize="18sp", typeface=Typeface.DEFAULT_BOLD, textColor=textColor}
},
{LinearLayout, orientation=0, layout_width=-1, gravity="center", layout_marginBottom="15dp",
{CheckBox, id="chkSound", text="🔊", textSize="16sp", checked=tasbeehBeepEnabled, textColor=textColor, layout_marginRight="10dp"},
{CheckBox, id="chkVib", text="📳", textSize="16sp", checked=tasbeehVibrateEnabled, textColor=textColor, layout_marginRight="10dp"},
{CheckBox, id="chkAwake", text="💡 Awake", textSize="16sp", checked=false, textColor=textColor}
},
{TextView, text=tr("Select Category:"), textSize="14sp", textColor=textColor, layout_width=-1, gravity="left", layout_marginBottom="5dp"},
{Spinner, id="categorySpinner", layout_width=-1, layout_marginBottom="10dp"},
{TextView, text="Select Wazeefa:", textSize="14sp", textColor=textColor, layout_width=-1, gravity="left", layout_marginBottom="5dp"},
{Spinner, id="wazeefaSpinner", layout_width=-1, layout_marginBottom="10dp"},
{TextView, id="txtWazeefaDisplay", text=wazaifArabicText[currentWazeefaIndex + 1], textSize="26sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, gravity="center", layout_marginBottom="10dp"},
{Spinner, id="targetSpinner", layout_width="200dp", layout_marginBottom="10dp"},
{ProgressBar, id="tasbeehProgress", style="?android:attr/progressBarStyleHorizontal", layout_width=-1, layout_marginBottom="15dp", max=tasbeehTarget, progress=tasbeehCount},
{TextView, id="txtCount", text=tostring(tasbeehCount), textSize="80sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, layout_marginBottom="20dp"},
{Button, id="btnTap", text="TAP", textSize="36sp", typeface=Typeface.DEFAULT_BOLD, layout_width="200dp", layout_height="200dp", backgroundColor="#4CAF50", textColor=-1},
{LinearLayout, orientation=1, layout_width=-1, layout_marginTop="20dp",
{LinearLayout, orientation=0, layout_width=-1, layout_marginBottom="5dp",
{Button, id="btnSave", text="💾 " .. tr("Save"), textSize="14sp", layout_weight=1, layout_marginRight="5dp", backgroundColor="#1976D2", textColor=-1},
{Button, id="btnRecent", text="🔁 " .. tr("Recent"), textSize="14sp", layout_weight=1, layout_marginLeft="5dp", backgroundColor="#FF8F00", textColor=-1}
},
{LinearLayout, orientation=0, layout_width=-1,
{Button, id="btnClearSaved", text="🧹 " .. tr("Clear"), textSize="14sp", layout_weight=1, layout_marginRight="5dp", backgroundColor="#757575", textColor=-1},
{Button, id="btnReset", text="❌ " .. tr("Reset"), textSize="14sp", layout_weight=1, layout_marginLeft="5dp", backgroundColor="#C62828", textColor=-1}
}
}
}
})
M.applyWallpaper(mainLayout, bgColor)
chkSound.setOnCheckedChangeListener(CompoundButton.OnCheckedChangeListener{onCheckedChanged=function(b, isChecked) tasbeehBeepEnabled=isChecked M.saveActiveTasbeehState() end})
chkVib.setOnCheckedChangeListener(CompoundButton.OnCheckedChangeListener{onCheckedChanged=function(b, isChecked) tasbeehVibrateEnabled=isChecked M.saveActiveTasbeehState() end})
chkAwake.setOnCheckedChangeListener(CompoundButton.OnCheckedChangeListener{onCheckedChanged=function(b, isChecked)
if isChecked then activity.getWindow().addFlags(128) else activity.getWindow().clearFlags(128) end
end})
categorySpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, wazaifCategories))
wazeefaSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, wazaifLabels))
wazeefaSpinner.setSelection(currentWazeefaIndex)
wazeefaSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p, v, pos, id) currentWazeefaIndex=pos txtWazeefaDisplay.setText(wazaifArabicText[pos+1]) M.saveActiveTasbeehState() end})
targetSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, targetLabels))
targetSpinner.setSelection(targetIndex)
targetSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p, v, pos, id) tasbeehTarget=targets[pos+1] tasbeehProgress.setMax(tasbeehTarget) if tasbeehTarget==9999999 then tasbeehProgress.setMax(100) tasbeehProgress.setProgress(100) end M.saveActiveTasbeehState() end})
btnTap.onClick = function()
if tasbeehVibrateEnabled then M.doVibrate(30) end
tasbeehCount = tasbeehCount + 1
lifetimeZikrTotal = lifetimeZikrTotal + 1
txtCount.setText(tostring(tasbeehCount))
txtLifetime.setText(tostring(lifetimeZikrTotal))
prefs.edit().putInt("lifetimeZikrTotal", lifetimeZikrTotal).apply()
if tasbeehTarget ~= 9999999 then tasbeehProgress.setProgress(tasbeehCount) end
M.saveActiveTasbeehState()
if tasbeehCount == tasbeehTarget and tasbeehTarget ~= 9999999 then
if tasbeehBeepEnabled then M.playBeep() end if tasbeehVibrateEnabled then M.doVibrate(500) end
Toast.makeText(activity, "MashAllah! Target Reached", 1).show()
end
end
btnSave.onClick = function() prefs.edit().putInt("savedCount", tasbeehCount).putInt("savedTarget", tasbeehTarget).putInt("savedWazeefa", currentWazeefaIndex).apply() Toast.makeText(activity, "Tasbeeh Saved!", 0).show() end
btnRecent.onClick = function()
local sCount = prefs.getInt("savedCount", -1)
if sCount == -1 then Toast.makeText(activity, "No saved data!", 0).show() else
tasbeehCount=sCount tasbeehTarget=prefs.getInt("savedTarget", 33) currentWazeefaIndex=prefs.getInt("savedWazeefa", 0)
txtCount.setText(tostring(tasbeehCount)) txtWazeefaDisplay.setText(wazaifArabicText[currentWazeefaIndex + 1])
wazeefaSpinner.setSelection(currentWazeefaIndex)
for i,v in ipairs(targets) do if v == tasbeehTarget then targetSpinner.setSelection(i - 1) break end end
if tasbeehTarget ~= 9999999 then tasbeehProgress.setMax(tasbeehTarget) tasbeehProgress.setProgress(tasbeehCount) end
M.saveActiveTasbeehState()
end
end
btnClearSaved.onClick = function() prefs.edit().remove("savedCount").remove("savedTarget").remove("savedWazeefa").apply() Toast.makeText(activity, "Saved Data Cleared!", 0).show() end
btnReset.onClick = function() tasbeehCount=0 txtCount.setText("0") tasbeehProgress.setProgress(0) M.saveActiveTasbeehState() if tasbeehVibrateEnabled then M.doVibrate(50) end end
end
function showSurahList()
screen = "surahlist"
local bgColor, textColor = M.getThemeColors()
local filteredSurahs = {} local filteredIndices = {}
for i,v in ipairs(surahNames) do
if not deletedSurahs[i] and pinned[i] then table.insert(filteredSurahs, "📌 " .. v) table.insert(filteredIndices, i) end
end
for i,v in ipairs(surahNames) do
if not deletedSurahs[i] and not pinned[i] then table.insert(filteredSurahs, v) table.insert(filteredIndices, i) end
end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor=appColorStr, layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showHome", showHome) end},
{TextView, text="Quran Pak (use the search bar on Home to find a Surah)", textSize="14sp", layout_marginLeft="10dp", textColor=-1}
},
{ListView, id="list", layout_width=-1, layout_height=0, layout_weight=1},
M.bottomTabs("quran")
})
M.applyWallpaper(mainLayout, bgColor)
local adapter = ArrayAdapter(activity, android.R.layout.simple_list_item_1, filteredSurahs)
list.setAdapter(adapter)
list.onItemClick = function(l, v, p, i) currentIndex = filteredIndices[i + 1] showPlayer(currentIndex) end
list.onItemLongClick = function(l, v, p, i)
local sIndex = filteredIndices[i + 1]
local sName = surahNames[sIndex]
AlertDialog.Builder(activity).setTitle(sName).setItems({"▶️ Play", "🔖 Bookmark", "📌 Pin", "📋 Copy", "🗑️ Delete", "❌ Cancel"}, {onClick=function(dialog, which)
if which == 0 then currentIndex = sIndex showPlayer(currentIndex)
elseif which == 1 then table.insert(bookmarks, sIndex) M.saveBookmarks() Toast.makeText(activity, "Bookmarked!", 0).show()
elseif which == 2 then pinned[sIndex] = not pinned[sIndex] M.savePinned() showSurahList()
elseif which == 3 then activity.getSystemService(Context.CLIPBOARD_SERVICE).setPrimaryClip(ClipData.newPlainText("Surah", sName)) Toast.makeText(activity, "Copied!", 0).show()
elseif which == 4 then deletedSurahs[sIndex] = true M.saveDeleted() showSurahList()
end
end}).show()
return true
end
end
function showBookmarksScreen()
screen = "bookmarks"
local bgColor, textColor = M.getThemeColors()
local filteredBms = {} local filteredIndices = {}
local function loadBm(query)
filteredBms = {} filteredIndices = {}
for i,v in ipairs(bookmarks) do
local sName = surahNames[v]
if sName:lower():find(query) or query == "" then table.insert(filteredBms, sName) table.insert(filteredIndices, v) end
end
end
loadBm("")
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor=appColorStr, layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), onClick=function() safeRun("showMore", showMore) end},
{EditText, id="etSearchBm", hint="Search Bookmarks...", layout_marginLeft="10dp", layout_weight=1, singleLine=true, textColor=-1, hintTextColor="#DDDDDD"},
{Button, text="🗑️ Clear", layout_marginLeft="5dp", onClick=function() bookmarks = {} M.saveBookmarks() showBookmarksScreen() end}
},
{ListView, id="bmList", layout_width=-1, layout_height=-1}
})
M.applyWallpaper(mainLayout, bgColor)
local adapter = ArrayAdapter(activity, android.R.layout.simple_list_item_1, filteredBms)
bmList.setAdapter(adapter)
etSearchBm.addTextChangedListener(TextWatcher{onTextChanged=function(c) loadBm(tostring(c):lower()) adapter = ArrayAdapter(activity, android.R.layout.simple_list_item_1, filteredBms) bmList.setAdapter(adapter) end})
bmList.onItemClick = function(l, v, p, i) M.hideKeyboard(etSearchBm) if #bookmarks > 0 then currentIndex = filteredIndices[i + 1] showPlayer(currentIndex) end end
bmList.onItemLongClick = function(l, v, p, i)
M.hideKeyboard(etSearchBm)
if #bookmarks > 0 then
local realIndex = filteredIndices[i+1]
AlertDialog.Builder(activity).setTitle("Options").setItems({"▶️ Play", "🔖 Remove", "❌ Cancel"}, {onClick=function(d, w)
if w == 0 then currentIndex = realIndex showPlayer(currentIndex)
elseif w == 1 then for idx, val in ipairs(bookmarks) do if val == realIndex then table.remove(bookmarks, idx) break end end M.saveBookmarks() showBookmarksScreen() end
end}).show()
end return true
end
end
function showSettings()
screen = "settings"
local bgColor, textColor = M.getThemeColors()
local reciterNames = {} for i, v in ipairs(reciters) do table.insert(reciterNames, v.name) end
local speedLabels = {"0.75x", "1.0x (Normal)", "1.25x", "1.5x", "2.0x"} local speedValues = {0.75, 1.0, 1.25, 1.5, 2.0}
local speedIndex = 1 for i,v in ipairs(speedValues) do if v == PS.speed then speedIndex = i - 1 break end end
local sleepLabels = {"Off", "15 Minutes", "30 Minutes", "45 Minutes", "60 Minutes"} local sleepValues = {0, 15, 30, 45, 60}
local sleepIndex = 0 for i,v in ipairs(sleepValues) do if v == sleepTimerMinutes then sleepIndex = i - 1 break end end
local seekLabels = {"5 Seconds", "10 Seconds", "15 Seconds", "20 Seconds", "25 Seconds", "30 Seconds", "1 Minute"} local seekValues = {5, 10, 15, 20, 25, 30, 60}
local seekIndex = 1 for i,v in ipairs(seekValues) do if v == seekSeconds then seekIndex = i - 1 break end end
V25.ensureTranslations()
local tarjumaLabels = V25_TRANSLATION_LABELS
local tarjumaIndex = 0 for i,v in ipairs(tarjumaLabels) do if v == translationMode then tarjumaIndex = i - 1 break end end
local urduVoiceLabels = {"Shamshad Ali Khan", "Farhat Hashmi", "Kanzul Iman"}
local urduVoiceValues = {"Shamshad", "Farhat", "Kanzul"}
local urduVoiceIndex = 0 for i,v in ipairs(urduVoiceValues) do if v == urduVoice then urduVoiceIndex = i - 1 break end end
local farsiVoiceLabels = {"Fooladvand + Hedayatfar", "Makarem + Kabiri"}
local farsiVoiceValues = {"Fooladvand", "Makarem"}
local farsiVoiceIndex = (farsiVoice == "Makarem") and 1 or 0
local repeatLabels = {"1x (No Repeat)", "2x", "3x", "5x", "10x"} local repeatValues = {1, 2, 3, 5, 10}
local repeatIndex = 0 for i,v in ipairs(repeatValues) do if v == PS.ayahRepeat then repeatIndex = i - 1 break end end
activity.setContentView(loadlayout{
ScrollView, id="mainLayout", layout_width=-1, layout_height=-1, fillViewport=true, backgroundColor=bgColor,
{LinearLayout, orientation=1, padding="20dp", layout_width=-1, layout_height=-1,
{TextView, text="Menu", textSize="24sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="20dp", textColor=appColorStr},
{TextView, text="Select Reciter (DI + " .. (#reciters-1) .. " others):", textSize="16sp", textColor=textColor, typeface=Typeface.DEFAULT_BOLD},
{Spinner, id="reciterSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="Skip/Rewind Time:", textSize="16sp", textColor=textColor},
{Spinner, id="seekSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="Playback Speed:", textSize="16sp", textColor=textColor},
{Spinner, id="speedSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="Sleep Timer:", textSize="16sp", textColor=textColor},
{Spinner, id="sleepSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="Tarjuma (Translation):", textSize="16sp", textColor=textColor},
{Spinner, id="tarjumaSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="Urdu Tarjuma Awaz (jab Tarjuma=Urdu ho):", textSize="16sp", textColor=textColor},
{Spinner, id="urduVoiceSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="Farsi Ayah Tarjuma Awaz (jab Tarjuma=Farsi ho):", textSize="16sp", textColor=textColor},
{Spinner, id="farsiVoiceSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="Ayat Repeat Count (Ayat-ba-Ayat mode, hifz ke liye):", textSize="16sp", textColor=textColor},
{Spinner, id="repeatCountSpinner", layout_width=-1, layout_marginTop="5dp", layout_marginBottom="15dp"},
{TextView, text="App Preferences:", textSize="16sp", textColor=appColorStr, typeface=Typeface.DEFAULT_BOLD},
{CheckBox, id="chkAutoNext", text="Auto Next Surah Mode", textSize="16sp", layout_marginTop="10dp", checked=autoNextMode, textColor=textColor},
{TextView, id="txtFavouriteReciter", text="Favourite Reciter: " .. ((V32.favouriteReciterName() ~= "") and V32.favouriteReciterName() or "koi save nahi"), textSize="15sp", textColor=textColor, layout_marginTop="16dp"},
{Button, id="btnSaveFavouriteReciter", text="Save Selected Reciter as Favourite", textSize="15sp", layout_width=-1, layout_marginTop="8dp", backgroundColor="#2E7D32", textColor=-1, contentDescription="Save the reciter selected above as favourite"},
{CheckBox, id="chkDailyAyah", text="Daily Ayah Notification (subah 7 baje)", textSize="16sp", layout_marginTop="16dp", checked=V32.dailyAyahEnabled(), textColor=textColor},
{Button, text="💬 " .. tr("Feedback & Support"), textSize="16sp", layout_width=-1, layout_marginTop="30dp", backgroundColor="#607D8B", textColor=-1, onClick=function() safeRun("showFeedback", showFeedback) end},
{Button, text="ℹ️ " .. tr("About App"), textSize="16sp", layout_width=-1, layout_marginTop="10dp", backgroundColor=appColorStr, textColor=-1, onClick=function() safeRun("showAbout", showAbout) end},
{LinearLayout, orientation=0, gravity="center", layout_marginTop="20dp", layout_width=-1,
{Button, text=tr("Back"), layout_weight=1, layout_marginRight="10dp", onClick=function() safeRun("showMore", showMore) end},
{Button, text="Exit App", layout_weight=1, backgroundColor="#C62828", textColor=-1, onClick=function() activity.finish() end}
}
}
})
M.applyWallpaper(mainLayout, bgColor)
reciterSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, reciterNames))
reciterSpinner.setSelection(math.min(currentReciter, #reciters) - 1)
reciterSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) currentReciter=pos+1 end})
seekSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, seekLabels)) seekSpinner.setSelection(seekIndex) seekSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) seekSeconds=seekValues[pos+1] end})
speedSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, speedLabels)) speedSpinner.setSelection(speedIndex) speedSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) savePlaybackSpeed(speedValues[pos+1]) if mp then applyPlaybackSpeed(mp) end if duaMp then applyPlaybackSpeed(duaMp) end end})
sleepSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, sleepLabels)) sleepSpinner.setSelection(sleepIndex) sleepSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) sleepTimerMinutes=sleepValues[pos+1] end})
tarjumaSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, tarjumaLabels)) tarjumaSpinner.setSelection(tarjumaIndex) tarjumaSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) M.saveTranslationMode(tarjumaLabels[pos+1]) end})
urduVoiceSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, urduVoiceLabels)) urduVoiceSpinner.setSelection(urduVoiceIndex) urduVoiceSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) M.saveUrduVoice(urduVoiceValues[pos+1]) end})
farsiVoiceSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, farsiVoiceLabels)) farsiVoiceSpinner.setSelection(farsiVoiceIndex) farsiVoiceSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) M.saveFarsiVoice(farsiVoiceValues[pos+1]) end})
repeatCountSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, repeatLabels)) repeatCountSpinner.setSelection(repeatIndex) repeatCountSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id) saveAyahRepeatCount(repeatValues[pos+1]) end})
chkAutoNext.setOnCheckedChangeListener(CompoundButton.OnCheckedChangeListener{onCheckedChanged=function(b, isChecked) autoNextMode=isChecked end})
btnSaveFavouriteReciter.onClick = function()
if V32.saveFavouriteReciter(currentReciter) then
txtFavouriteReciter.setText("Favourite Reciter: " .. V32.favouriteReciterName())
Toast.makeText(activity, "Favourite reciter save ho gaya: " .. V32.favouriteReciterName(), 1).show()
end
end
chkDailyAyah.setOnCheckedChangeListener(CompoundButton.OnCheckedChangeListener{onCheckedChanged=function(b, isChecked)
prefs.edit().putBoolean("dailyAyahNotification", isChecked).apply()
V32.scheduleDailyAyah()
Toast.makeText(activity, isChecked and "Daily Ayah notification ON - roz subah 7 baje ayat aayegi." or "Daily Ayah notification OFF.", 1).show()
end})
end
function showFeedback()
screen = "feedback"
local bgColor, textColor = M.getThemeColors()
local supportMsg = "Assalam-o-Alaikum! 🌟\n\nWe hope this application helps you in your spiritual journey and becomes a source of Sadqa-e-Jariyah. Your feedback, support, and bug reports are highly valuable to us.\n\nJoin our community using the official links below to stay updated, suggest new features, or connect with the developers.\n\nJazakAllah Khair,\nQuran Majeed Team"
local waMsg = URLEncoder.encode("Assalam-o-Alaikum Numan bhai! MashAllah 'Quran Majeed' app bohot behtareen hai. Allah Pak is koshish ko qabool farmaye aur ise sab ke liye Sadqa-e-Jariyah banaye. Ameen.")
local waNumberUrl = "https://wa.me/923145406759?text=" .. waMsg
activity.setContentView(loadlayout{
ScrollView, layout_width=-1, layout_height=-1, fillViewport=true, backgroundColor=bgColor,
{LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center_horizontal",
{TextView, text=tr("Feedback & Support"), textSize="24sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="20dp", layout_marginTop="10dp", textColor=appColorStr},
{LinearLayout, orientation=1, layout_width=-1, padding="15dp", layout_marginBottom="20dp", backgroundColor="#1A000000",
{TextView, text=supportMsg, textSize="15sp", gravity="left", textColor=textColor}
},
{Button, text="📱 " .. tr("Direct WhatsApp Feedback"), textSize="14sp", layout_width=-1, layout_marginBottom="20dp", backgroundColor="#25D366", textColor=-1, onClick=function() M.openLinkAndClose(waNumberUrl) end},
{Button, text="💬 Join WhatsApp Group 1", textSize="14sp", layout_width=-1, layout_marginBottom="10dp", backgroundColor="#075E54", textColor=-1, onClick=function() M.openLinkAndClose("https://chat.whatsapp.com/DJY36CzqJdO7uYMsUi1fXp") end},
{Button, text="💬 Join WhatsApp Group 2", textSize="14sp", layout_width=-1, layout_marginBottom="10dp", backgroundColor="#075E54", textColor=-1, onClick=function() M.openLinkAndClose("https://chat.whatsapp.com/KzqqC44433PF2iwsXNd93p") end},
{Button, text="💬 Join WhatsApp Group 3", textSize="14sp", layout_width=-1, layout_marginBottom="10dp", backgroundColor="#075E54", textColor=-1, onClick=function() M.openLinkAndClose("https://chat.whatsapp.com/FsiATGe2BAb2rfNWolL3k4") end},
{Button, text="💬 Join WhatsApp Group 4", textSize="14sp", layout_width=-1, layout_marginBottom="10dp", backgroundColor="#075E54", textColor=-1, onClick=function() M.openLinkAndClose("https://chat.whatsapp.com/JGz8fgOFXth9cTWh3IRF7s?s=cl&p=a&mlu=4") end},
{Button, text="📢 Follow WhatsApp Channel", textSize="14sp", layout_width=-1, layout_marginBottom="10dp", backgroundColor="#128C7E", textColor=-1, onClick=function() M.openLinkAndClose("https://whatsapp.com/channel/0029Vb7I39ILikgHRF0PBV3k") end},
{Button, text="📺 Subscribe YouTube Channel", textSize="14sp", layout_width=-1, layout_marginBottom="30dp", backgroundColor="#FF0000", textColor=-1, onClick=function() M.openLinkAndClose("https://youtube.com/@friendtagresourcesteam?si=mT_M3jqVLcpwlRjN") end},
{Button, text=tr("Back"), layout_width=-1, backgroundColor=appColorStr, textColor=-1, onClick=function() safeRun("showSettings", showSettings) end}
}
})
M.applyWallpaper(mainLayout, bgColor)
end
function showAbout()
screen = "about"
local bgColor, textColor = M.getThemeColors()
local infoText = [[QURAN MAJEED v3.2.9

WHAT'S NEW IN v3.2.9:
- Listening Library hang fix: categories open
  instantly, each category loads only on tap,
  track lists build in small parts.
- Open fix: the tool opens even if a data file is
  missing or damaged, and repairs it in background.
- Listening Library in the More menu: 21 categories,
  973 tracks. Live Tilawat Radio Makkah and Madinah,
  Seerat, Sahaba Stories, Kids Stories, Durood and
  Azkar, More Tafseer, Hamd, Manqabat, Ramzan and
  Karbala Bayanat, Women Bayanat, Islamic Quiz,
  Daily Dua, Friday Khutba, Qawwali, Sufi Kalam,
  Islamic Songs for Kids, Azaan Collection, Special
  Surahs, Ruqyah and Istikhara Dua.
- My Favourites and Continue Listening for
  listening tracks.
- Sleep Timer fixed: playback pauses automatically.
- Download listening tracks for offline play.
  Live radio plays online only.
- Fast open kept: Home opens first.

WHAT WAS NEW IN v3.2.4:
* Naats: kul 55 collections, 5,254 naats
  (41 nayi collections, 3,762 naats add).
  Language categories: Urdu 2,989, Arabic 1,200,
  Pashto 311, Bengali 205, Sindhi 177, Malay 124,
  Indonesian 94, English 86, English/Arabic 46,
  Turkish 16, Punjabi 6.
* Bayanat: kul 41 collections, 3,678 bayanat
  (29 nayi collections, 2,215 bayanat add),
  Women aur Karbala bayanat shamil.
  Urdu / English categories mein khulte hain.
* Audio Books: kul 222 entries, 18,459 tracks.
* Sahih al-Bukhari (Arabic): mukammal 7,563
  hadith, 76 categories mein 100-100 ki list.
* 11 naye surah translations (har ek 114 surah):
  Turkish, Turkish (Saad Al-Ghamdi), Indonesian,
  German (sirf tarjuma), Tamil, Malayalam,
  Swahili, Swahili (sirf tarjuma), Korean,
  Pashto (Mishary), Urdu Maududi (Mishary).
* 30 Para translations audio books mein:
  Russian, Somali, Azerbaijani, Turkish Diyanet
  (har ek 30 para).
* Duplicate cheezein add nahi ki gayeen.
* Namaz countdown: home screen par agli namaz,
  us ka waqt aur baaki reh jaane wala waqt.
* Last played resume: Continue Listening se
  wahin se shuru karein jahan tilawat chhodi thi.
* Favourite reciter save: Menu se pasandeeda
  qari save karein.
* Ayat WhatsApp share: Ayat-ba-Ayat mein ayat
  par long-press karke WhatsApp par bhejein.
* Daily Ayah notification: roz subah 7 baje
  ek ayat (Menu se ON karein).
* Hifz Mode: ayat chhupa kar yaad practice.
* Urdu search: Urdu naam / lafz se search.
* English labels: Naats, Bayanat aur saari lists
  ke naam English mein announce honge.
* Crash fix: v3.2.3 khulte hi band ho jata tha,
  woh theek hai. Tool foran khulta hai, nayi
  data files peeche ek ek karke aati hain.
* Update ke baad pehli dafa What's New dialogue
  aayega, OK dabane par dobara nahi aayega.
* Pehli dafa internet ON rakhein: 12 data files
  download hokar save ho jayengi, phir offline.
* Social Media Support option nahi hai.
  Feedback option aur number maujood hai.

Quran Majeed mein Surah, Para, Ayat-ba-Ayat, Ruku aur
Word-by-Word tilawat, mukhtalif qari aur tarjume, Hadith,
daily duas, azan aur namaz times, digital tasbeeh,
bookmarks, offline download aur search shamil hain.

Quran Majeed - Version 3.2.9
Developed by All Technology Update]]
pcall(function() infoText = infoText .. "\n\nLast open: Home screen " .. prefs.getString("lastStartupHomeMs", "?") .. " ms mein khuli." end)
activity.setContentView(loadlayout{
ScrollView, id="mainLayout", layout_width=-1, layout_height=-1, fillViewport=true, backgroundColor=bgColor,
{LinearLayout, orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center_horizontal",
{TextView, text=tr("About App"), textSize="24sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="20dp", layout_marginTop="10dp", textColor=appColorStr},
{TextView, text=infoText, textSize="14sp", gravity="left", layout_marginBottom="40dp", textColor=textColor},
{Button, text=tr("Back"), layout_width=-1, backgroundColor=appColorStr, textColor=-1, onClick=function() safeRun("showSettings", showSettings) end}
}
})
M.applyWallpaper(mainLayout, bgColor)
end
function playNextSurah() if currentIndex < #surahNames then currentIndex = currentIndex + 1 showPlayer(currentIndex) end end
function playPrevSurah() if currentIndex > 1 then currentIndex = currentIndex - 1 showPlayer(currentIndex) end end
function V25.buildErrorReport(title, errText)
local function g(f) local ok, v = pcall(f) if ok and v ~= nil then return tostring(v) end return "?" end
local lines = {}
table.insert(lines, "Quran Majeed v3.2.9 - ERROR REPORT")
table.insert(lines, "Time     : " .. g(function() return os.date("%Y-%m-%d %H:%M:%S") end))
table.insert(lines, "Screen   : " .. tostring(screen))
table.insert(lines, "Where    : " .. tostring(title or "Unknown"))
table.insert(lines, "Android  : " .. g(function() return Build.VERSION.RELEASE end) .. " (SDK " .. g(function() return Build.VERSION.SDK_INT end) .. ")")
table.insert(lines, "Device   : " .. g(function() return Build.MANUFACTURER end) .. " " .. g(function() return Build.MODEL end))
table.insert(lines, "Location : " .. tostring(savedCity) .. ", " .. tostring(savedCountry))
table.insert(lines, "------------------------------------------")
table.insert(lines, tostring(errText))
return table.concat(lines, "\n")
end
function V25.copyTextToClipboard(txt)
local ok = pcall(function()
activity.getSystemService(Context.CLIPBOARD_SERVICE).setPrimaryClip(ClipData.newPlainText("Quran Majeed", tostring(txt)))
end)
if ok then
pcall(function() Toast.makeText(activity, "Copy ho gaya! Ab paste kar ke bhejein.", 0).show() end)
else
pcall(function() Toast.makeText(activity, "Copy nahi ho saka - text ko long-press kar ke select karein.", 1).show() end)
end
end
function showErrorDialog(title, errText)
local ok = pcall(function()
local msg = V25.buildErrorReport(title, errText)
local tv = TextView(activity)
tv.setText(msg)
pcall(function() tv.setTextIsSelectable(true) end)
pcall(function() tv.setPadding(24, 18, 24, 18) end)
pcall(function() tv.setTextSize(11) end)
AlertDialog.Builder(activity)
.setTitle("⚠ " .. tostring(title or "Error") .. " - Copy / Share karein")
.setView(tv)
.setPositiveButton("Copy", {onClick=function() V25.copyTextToClipboard(msg) end})
.setNeutralButton("Share", {onClick=function()
pcall(function()
local shareIntent = Intent(Intent.ACTION_SEND)
shareIntent.setType("text/plain")
shareIntent.putExtra(Intent.EXTRA_SUBJECT, "Quran Majeed v3.2.9 error report")
shareIntent.putExtra(Intent.EXTRA_TEXT, msg)
activity.startActivity(Intent.createChooser(shareIntent, "Error bhejein (WhatsApp / Email)"))
end)
end})
.setNegativeButton("Cancel", nil)
.show()
end)
if not ok then
pcall(function() Toast.makeText(activity, "Error: " .. tostring(errText), 1).show() end)
end
end
function safeRun(label, fn, ...)
if type(fn) ~= "function" then return false end
local unpackFn = table.unpack or unpack
local args = {...}
local ok, err = xpcall(function() return fn(unpackFn(args)) end, function(e)
local tb = tostring(e)
pcall(function() if debug and debug.traceback then tb = debug.traceback(tostring(e), 2) end end)
return tb
end)
if not ok then showErrorDialog(label or "Error", err) end
return ok, err
end
function downloadSurah(url, fileName, title)
local ok, err = pcall(function()
local req = DownloadManager.Request(Uri.parse(url))
req.setTitle(title)
req.setDescription("Downloading...")
req.setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
req.setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, "Quran_Files/" .. fileName)
activity.getSystemService(Context.DOWNLOAD_SERVICE).enqueue(req)
end)
if ok then
Toast.makeText(activity, "Download shuru ho gaya... khatam hote hi is Surah screen par wapis aakar offline play karein.", 1).show()
else
showErrorDialog("Download Error", err)
end
end
function confirmDelete(filePath, onSuccess) AlertDialog.Builder(activity).setTitle("Delete Confirmation").setMessage("Delete this offline file?").setPositiveButton("Yes", {onClick=function() local f=File(filePath) if f.exists() then f.delete() end Toast.makeText(activity,"Deleted",0).show() if onSuccess then onSuccess() end end}).setNegativeButton("No", nil).show() end
local rukuCache = {}
local ayahTextCache = {}
M.getSurahMetaCachePath = function(surahIdx) return activity.getCacheDir().getAbsolutePath() .. "/meta_surah" .. surahIdx .. ".json" end
M.saveSurahMetaToDisk = function(surahIdx, list, texts)
pcall(function()
local f = io.open(M.getSurahMetaCachePath(surahIdx), "w")
if f then
for _, r in ipairs(list) do
for a = r.startAyah, r.endAyah do
f:write(tostring(a) .. "|" .. tostring(r.globalRuku) .. "|" .. tostring(texts[a] or "") .. "\n")
end
end
f:close()
end
end)
end
M.loadSurahMetaFromDisk = function(surahIdx)
local path = M.getSurahMetaCachePath(surahIdx)
if not File(path).exists() then return nil, nil end
local ok, list, texts = pcall(function()
local f = io.open(path, "r")
if not f then return nil, nil end
local list2 = {}
local texts2 = {}
local curRuku = nil
for lineStr in f:lines() do
local aStr, rStr, txt = lineStr:match("^(%d+)|(%d+)|(.*)$")
if aStr then
local a = tonumber(aStr)
local rukuNum = tonumber(rStr)
texts2[a] = txt
if not curRuku or curRuku.globalRuku ~= rukuNum then
curRuku = {globalRuku=rukuNum, startAyah=a, endAyah=a}
table.insert(list2, curRuku)
else
curRuku.endAyah = a
end
end
end
f:close()
return list2, texts2
end)
if ok then return list, texts end
return nil, nil
end
M.fetchSurahMeta = function(surahIdx, callback)
if rukuCache[surahIdx] and ayahTextCache[surahIdx] then callback(rukuCache[surahIdx], ayahTextCache[surahIdx]) return end
local diskList, diskTexts = M.loadSurahMetaFromDisk(surahIdx)
if diskList and diskTexts and next(diskTexts) then
rukuCache[surahIdx] = diskList
ayahTextCache[surahIdx] = diskTexts
callback(diskList, diskTexts)
return
end
Thread(Runnable{run=function()
local ok, result, texts = pcall(function()
local conn = URL("https://api.alquran.cloud/v1/surah/" .. surahIdx .. "/quran-uthmani").openConnection()
conn.setConnectTimeout(10000) conn.setReadTimeout(15000)
local reader = BufferedReader(InputStreamReader(conn.getInputStream()))
local res = "" local line = reader.readLine()
while line do res = res..line line = reader.readLine() end
reader.close()
local JSONObject = luajava.bindClass("org.json.JSONObject")
local root = JSONObject(res)
local data = root.getJSONObject("data")
local ayahs = data.getJSONArray("ayahs")
local list = {}
local ayahTexts = {}
local curRuku = nil
for i=0, ayahs.length()-1 do
local a = ayahs.getJSONObject(i)
local ayahNum = a.getInt("numberInSurah")
local rukuNum = a.getInt("ruku")
ayahTexts[ayahNum] = tostring(a.getString("text"))
if not curRuku or curRuku.globalRuku ~= rukuNum then
curRuku = {globalRuku=rukuNum, startAyah=ayahNum, endAyah=ayahNum}
table.insert(list, curRuku)
else
curRuku.endAyah = ayahNum
end
end
return list, ayahTexts
end)
handler.post(Runnable{run=function()
if ok and result and #result > 0 then
rukuCache[surahIdx] = result
ayahTextCache[surahIdx] = texts or {}
M.saveSurahMetaToDisk(surahIdx, result, texts or {})
callback(result, ayahTextCache[surahIdx])
else
callback(nil, nil)
end
end})
end}).start()
end
local WBW = { player=nil, timingIndex=nil, words=nil, timings=nil, wordIdx=1, surahIdx=1, ayahNum=1, autoAdv=false, stopHandle=nil, pendingWordDuration=200, onWordPlaybackDone=nil, timingUrl="https://github.com/cpfair/quran-align/releases/download/release-2016-11-24/Alafasy_128kbps.json", timingCachePath=ayahAudioDir .. "wbw_timing_alafasy.json", timingLoadError=nil, }
function wbwStopAudio()
WBW.onWordPlaybackDone = nil
if WBW.stopHandle then pcall(function() handler.removeCallbacks(WBW.stopHandle) end) WBW.stopHandle = nil end
if WBW.player then
local oldP = WBW.player
WBW.player = nil
Thread(Runnable{run=function()
pcall(function() if oldP.isPlaying() then oldP.stop() end end)
pcall(function() oldP.release() end)
end}).start()
end
end
function httpGetFollowRedirects(urlStr, maxRedirects)
local curUrl = urlStr
for i = 1, (maxRedirects or 5) do
local conn = URL(curUrl).openConnection()
conn.setConnectTimeout(20000) conn.setReadTimeout(60000)
conn.setInstanceFollowRedirects(false)
pcall(function() conn.setRequestProperty("User-Agent", "Mozilla/5.0") end)
local rc = conn.getResponseCode()
if rc >= 300 and rc < 400 then
local loc = conn.getHeaderField("Location")
pcall(function() conn.disconnect() end)
if not loc or loc == "" then error("Redirect mila lekin Location header khaali tha") end
curUrl = loc
else
if rc ~= 200 then error("HTTP " .. rc) end
local reader = BufferedReader(InputStreamReader(conn.getInputStream()))
local res = "" local line = reader.readLine()
while line do res = res..line line = reader.readLine() end
reader.close()
return res
end
end
error("Bohot zyada redirects (5+)")
end
function wbwLoadTimingIndex(onDone)
if WBW.timingIndex then onDone(true) return end
Thread(Runnable{run=function()
local ok, raw = pcall(function()
if File(WBW.timingCachePath).exists() and File(WBW.timingCachePath).length() > 1000 then
local f = io.open(WBW.timingCachePath, "r")
local c = f:read("*a")
f:close()
return c
end
local res = httpGetFollowRedirects(WBW.timingUrl, 5)
pcall(function()
local fo = io.open(WBW.timingCachePath, "w")
fo:write(res)
fo:close()
end)
return res
end)
if not ok or not raw then
WBW.timingLoadError = "Timing file download nahi hui: " .. tostring(raw)
handler.post(Runnable{run=function() onDone(false) end})
return
end
local idx = {}
local pok, perr = pcall(function()
local JSONArray = luajava.bindClass("org.json.JSONArray")
local arr = JSONArray(raw)
for i=0, arr.length()-1 do
local o = arr.getJSONObject(i)
local s = o.getInt("surah")
local a = o.getInt("ayah")
local segsJson = o.getJSONArray("segments")
local segs = {}
for j=0, segsJson.length()-1 do
local seg = segsJson.getJSONArray(j)
segs[#segs+1] = {seg.getInt(0), seg.getInt(1), seg.getInt(2), seg.getInt(3)}
end
idx[string.format("%d_%d", s, a)] = segs
end
end)
if not pok then WBW.timingLoadError = "Timing file parse nahi hui: " .. tostring(perr) end
handler.post(Runnable{run=function()
if pok then WBW.timingIndex = idx end
onDone(pok)
end})
end}).start()
end
function wbwLoadAyah(surahIdx, ayahNum, onReady)
wbwLoadTimingIndex(function(timingOk)
M.fetchSurahMeta(surahIdx, function(list, texts)
if not texts or not texts[ayahNum] then
onReady(false, "Ayat ka text load nahi hua. Internet check karein.")
return
end
local words = {}
for w in tostring(texts[ayahNum]):gmatch("%S+") do words[#words+1] = w end
WBW.words = words
local segs = (WBW.timingIndex and WBW.timingIndex[string.format("%d_%d", surahIdx, ayahNum)]) or {}
local tim = {}
for _, seg in ipairs(segs) do
local ws, we, st, en = seg[1], seg[2], seg[3], seg[4]
for i = ws, we - 1 do tim[i+1] = {st, en} end
end
local hasExactTiming = next(tim) ~= nil
WBW.timings = tim
WBW.wordIdx = 1
local localPath = M.getAyahAudioLocal(surahIdx, ayahNum)
local playUrl = File(localPath).exists() and localPath or M.buildAyahUrl(surahIdx, ayahNum)
wbwStopAudio()
local ok = pcall(function()
WBW.player = MediaPlayer()
pcall(function() WBW.player.setAudioStreamType(AudioManager.STREAM_MUSIC) end)
pcall(function() WBW.player.setWakeMode(activity, PowerManager.PARTIAL_WAKE_LOCK) end)
WBW.player.setDataSource(playUrl)
WBW.player.setOnPreparedListener(MediaPlayer.OnPreparedListener{onPrepared=function(p)
if not hasExactTiming then
local dur = 0
pcall(function() dur = p.getDuration() end)
if dur and dur > 0 and #words > 0 then
local est = {}
for i = 1, #words do
est[i] = {math.floor((i-1) * dur / #words), math.floor(i * dur / #words)}
end
WBW.timings = est
end
end
onReady(true, nil, hasExactTiming)
end})
WBW.player.setOnSeekCompleteListener(MediaPlayer.OnSeekCompleteListener{onSeekComplete=function(p)
pcall(function() p.start() end)
WBW.stopHandle = Runnable{run=function()
pcall(function() if WBW.player and WBW.player.isPlaying() then WBW.player.pause() end end)
WBW.stopHandle = nil
if screen == "wbwmode" and WBW.onWordPlaybackDone then WBW.onWordPlaybackDone() end
end}
handler.postDelayed(WBW.stopHandle, WBW.pendingWordDuration)
end})
WBW.player.setOnErrorListener(MediaPlayer.OnErrorListener{onError=function(p,w,e)
if playUrl ~= localPath then
Toast.makeText(activity, "Online stream nahi hui - internet check kar ke dobara try karein.", 1).show()
onReady(false, "Ayat ki audio online load nahi hui (auto-download ab band hai - hang fix).")
else
onReady(false, "Ayat ki audio load nahi hui (downloaded file kharab hai).")
end
return true
end})
WBW.player.prepareAsync()
end)
if not ok then onReady(false, "Audio player error.") end
end)
end)
end
function showWbwStartDialog(surahIdx)
local mx = surahAyahCounts[surahIdx] or 1
local defaultAyah = lastAyahProgress[surahIdx] or 1
local inp = EditText(activity)
inp.setHint("Ayat number (1-" .. mx .. ")")
inp.setText(tostring(defaultAyah))
AlertDialog.Builder(activity).setTitle("Word-by-Word: " .. surahNames[surahIdx]).setView(inp).setPositiveButton("Shuru Karein", {onClick=function()
local av = tonumber(inp.getText().toString()) or 1
if av < 1 then av = 1 end
if av > mx then av = mx end
showWordByWordMode(surahIdx, av)
end}).setNegativeButton("Cancel", nil).show()
end
function showWordByWordMode(surahIdx, startAyah)
screen = "wbwmode"
WBW.surahIdx = surahIdx
WBW.ayahNum = startAyah or 1
wbwStopAudio()
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), contentDescription="Back to Surah player", onClick=function() wbwStopAudio() showPlayer(WBW.surahIdx) end},
{TextView, id="wbwHeaderTxt", text=surahNames[surahIdx] .. " - Ayat " .. WBW.ayahNum .. "/" .. (surahAyahCounts[surahIdx] or "?"), textSize="14sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, id="wbwStatusTxt", text="Loading...", textSize="12sp", textColor="#777777", padding="6dp", gravity="center"},
{TextView, id="wbwWordTxt", text="", textSize="46sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, gravity="center", padding="10dp", layout_width=-1, layout_height=0, layout_weight=3, contentDescription="Current word"},
{TextView, id="wbwCountTxt", text="", textSize="13sp", textColor=textColor, gravity="center"},
{LinearLayout, orientation=0, gravity="center", layout_width=-1, layout_marginTop="10dp",
{Button, id="wbwPrevWordBtn", text="Prev Lafz", textSize="13sp", layout_weight=1, layout_margin="2dp", contentDescription="Previous word"},
{Button, id="wbwPlayWordBtn", text="Sunein", textSize="14sp", typeface=Typeface.DEFAULT_BOLD, layout_weight=1.2, layout_margin="2dp", contentDescription="Play this word"},
{Button, id="wbwNextWordBtn", text="Next Lafz", textSize="13sp", layout_weight=1, layout_margin="2dp", contentDescription="Next word"}
},
{LinearLayout, orientation=0, gravity="center", layout_width=-1, layout_marginTop="8dp",
{Button, id="wbwAutoBtn", text="Auto: OFF", textSize="12sp", layout_weight=1, layout_margin="2dp", contentDescription="Toggle auto advance to next word"},
{Button, id="wbwPrevAyahBtn", text="Pichli Ayat", textSize="12sp", layout_weight=1, layout_margin="2dp", contentDescription="Previous Ayat"},
{Button, id="wbwNextAyahBtn", text="Agli Ayat", textSize="12sp", layout_weight=1, layout_margin="2dp", contentDescription="Next Ayat"}
}
})
M.applyWallpaper(mainLayout, bgColor)
local function renderWord()
if WBW.words and WBW.words[WBW.wordIdx] then
pcall(function()
wbwWordTxt.setText(WBW.words[WBW.wordIdx])
wbwCountTxt.setText("Lafz " .. WBW.wordIdx .. " / " .. #WBW.words)
end)
end
end
local playCurrentWord
playCurrentWord = function()
if WBW.stopHandle then pcall(function() handler.removeCallbacks(WBW.stopHandle) end) WBW.stopHandle = nil end
if not WBW.player then
Toast.makeText(activity, "Audio abhi taiyar nahi hui, thoda intezar karein.", 0).show()
return
end
local t = WBW.timings and WBW.timings[WBW.wordIdx]
if not t then
local dur = 0
pcall(function() dur = WBW.player.getDuration() end)
if dur and dur > 0 and WBW.words and #WBW.words > 0 then
local st = math.floor((WBW.wordIdx - 1) * dur / #WBW.words)
local en = math.floor(WBW.wordIdx * dur / #WBW.words)
t = {st, en}
WBW.timings = WBW.timings or {}
WBW.timings[WBW.wordIdx] = t
end
end
if not t then
Toast.makeText(activity, "Is lafz ke liye audio timing nahi mili (audio duration abhi maloom nahi ho saki).", 0).show()
return
end
local st, en = t[1], t[2]
WBW.pendingWordDuration = math.max(en - st, 200)
pcall(function() WBW.player.seekTo(st) end)
end
WBW.onWordPlaybackDone = function()
if WBW.autoAdv and WBW.words and WBW.wordIdx < #WBW.words then
WBW.wordIdx = WBW.wordIdx + 1
renderWord()
playCurrentWord()
end
end
local function loadAndRender()
pcall(function()
wbwStatusTxt.setText("Loading...")
wbwWordTxt.setText("")
wbwHeaderTxt.setText(surahNames[WBW.surahIdx] .. " - Ayat " .. WBW.ayahNum .. "/" .. (surahAyahCounts[WBW.surahIdx] or "?"))
end)
wbwLoadAyah(WBW.surahIdx, WBW.ayahNum, function(ok, err, exact)
if screen ~= "wbwmode" then return end
if ok then
pcall(function()
if exact then
wbwStatusTxt.setText("Reciter: Mishary Alafasy - lafz par Sunein dabayein")
else
wbwStatusTxt.setText("Reciter: Mishary Alafasy - andazan (approximate) taqseem, is ayat ke liye exact lafz-timing maujood nahi")
end
M.saveLastAyahProgress(WBW.surahIdx, WBW.ayahNum)
end)
renderWord()
else
pcall(function() wbwStatusTxt.setText(err or "Load nahi hua.") end)
end
end)
end
wbwPlayWordBtn.onClick = function() playCurrentWord() end
wbwPrevWordBtn.onClick = function() if WBW.words and WBW.wordIdx > 1 then WBW.wordIdx = WBW.wordIdx - 1 renderWord() end end
wbwNextWordBtn.onClick = function() if WBW.words and WBW.wordIdx < #WBW.words then WBW.wordIdx = WBW.wordIdx + 1 renderWord() end end
wbwAutoBtn.onClick = function()
WBW.autoAdv = not WBW.autoAdv
wbwAutoBtn.setText(WBW.autoAdv and "Auto: ON" or "Auto: OFF")
pcall(function() wbwAutoBtn.setBackgroundColor(Color.parseColor(WBW.autoAdv and "#1565C0" or "#607D8B")) end)
end
wbwPrevAyahBtn.onClick = function()
if WBW.ayahNum > 1 then WBW.ayahNum = WBW.ayahNum - 1
elseif WBW.surahIdx > 1 then WBW.surahIdx = WBW.surahIdx - 1 WBW.ayahNum = surahAyahCounts[WBW.surahIdx] or 1
else return end
wbwStopAudio()
loadAndRender()
end
wbwNextAyahBtn.onClick = function()
local mx = surahAyahCounts[WBW.surahIdx] or 1
if WBW.ayahNum < mx then WBW.ayahNum = WBW.ayahNum + 1
elseif WBW.surahIdx < 114 then WBW.surahIdx = WBW.surahIdx + 1 WBW.ayahNum = 1
else return end
wbwStopAudio()
loadAndRender()
end
loadAndRender()
end
function showAyahByAyah(surahIdx, autoPlayAyat)
screen = "ayahmode"
local bgColor, textColor = M.getThemeColors()
local totalAyahs = surahAyahCounts[surahIdx] or 0
local alreadyDownloaded = 0
for a=1, totalAyahs do
if File(M.getAyahAudioLocal(surahIdx, a)).exists() then alreadyDownloaded = alreadyDownloaded + 1 end
end
local hifzMode = false
local ayahTextsLoaded = nil
local function buildLabels(texts)
if texts then ayahTextsLoaded = texts end
local labels = {}
for a=1, totalAyahs do
if hifzMode then
table.insert(labels, "Ayat " .. a .. "  -  (Hifz: ayat chhupi hui hai, tap karke sunein, long-press se dekhein)")
elseif ayahTextsLoaded and ayahTextsLoaded[a] then
table.insert(labels, "Ayat " .. a .. "  -  " .. ayahTextsLoaded[a])
else
table.insert(labels, "Ayat " .. a)
end
end
return labels
end
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), contentDescription="Back to Surah player", onClick=function() showPlayer(surahIdx) end},
{TextView, text=surahNames[surahIdx] .. " - Ayat-ba-Ayat", textSize="15sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, id="txtAyahStatus", text="Reciter: Mishary Alafasy (fixed reciter for this mode). Tap an Ayat to play it, long-press for Copy/Share.", textSize="11sp", textColor="#777777", padding="8dp"},
(lastAyahProgress[surahIdx] and {Button, id="btnResumeAyah", text="Resume from Ayat " .. lastAyahProgress[surahIdx], textSize="13sp", backgroundColor="#FF8F00", textColor=-1, layout_margin="8dp"}) or {LinearLayout, orientation=0, layout_width=-1, layout_height=0},
{LinearLayout, orientation=0, gravity="center_vertical", layout_width=-1, padding="8dp",
{TextView, text="Ayat Repeat:", textSize="13sp", textColor=textColor, layout_marginRight="8dp"},
{Spinner, id="ayahRepeatSpinner", layout_width=0, layout_weight=1}
},
{TextView, id="txtDownloadProgress", text="Downloaded for offline: " .. alreadyDownloaded .. " / " .. totalAyahs, textSize="12sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, padding="8dp"},
{Button, id="btnDownloadAllAyahs", text="Download All Ayahs for Offline", textSize="13sp", backgroundColor="#1976D2", textColor=-1, layout_margin="8dp"},
{Button, id="btnHifzMode", text="Hifz Mode: OFF (ayat chhupayein)", textSize="13sp", backgroundColor="#B71C1C", textColor=-1, layout_margin="8dp", contentDescription="Toggle hifz mode, hide ayah text for memorization practice"},
{ListView, id="ayahList", layout_width=-1, layout_height=0, layout_weight=1}
})
M.applyWallpaper(mainLayout, bgColor)
do
local repLabels = {"1x (No Repeat)", "2x", "3x", "5x", "10x"}
local repValues = {1, 2, 3, 5, 10}
local repIndex = 0
for i,v in ipairs(repValues) do if v == PS.ayahRepeat then repIndex = i - 1 break end end
ayahRepeatSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, repLabels))
ayahRepeatSpinner.setSelection(repIndex)
ayahRepeatSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id)
saveAyahRepeatCount(repValues[pos+1])
end})
end
local function playAyahRepeated(n, remainingRepeats)
if n < 1 or n > totalAyahs then return end
if remainingRepeats < 1 then return end
local repeatTotal = PS.ayahRepeat
local repeatNow = repeatTotal - remainingRepeats + 1
local statusSuffix = (repeatTotal > 1) and (" (repeat " .. repeatNow .. "/" .. repeatTotal .. ")") or ""
pcall(function() txtAyahStatus.setText("Playing Ayat " .. n .. " of " .. totalAyahs .. statusSuffix) end)
M.saveLastAyahProgress(surahIdx, n)
local function afterOneRound()
if remainingRepeats > 1 then playAyahRepeated(n, remainingRepeats - 1) end
end
M.playReliable(M.buildAyahUrl(surahIdx, n), M.getAyahAudioLocal(surahIdx, n), surahNames[surahIdx] .. " Ayat " .. n, nil, function()
if translationMode == "Urdu" then
local uUrl, uPath = M.currentUrduAyahPair(surahIdx, n)
M.playReliable(uUrl, uPath, surahNames[surahIdx] .. " Ayat " .. n .. " (Urdu)", nil, afterOneRound)
elseif translationMode == "English" then
M.playReliable(M.buildEnglishAyahUrl(surahIdx, n), M.getEnglishAyahAudioLocal(surahIdx, n), surahNames[surahIdx] .. " Ayat " .. n .. " (English)", nil, afterOneRound)
elseif translationMode == "Farsi" then
M.playReliable(M.buildFarsiAyahUrl(surahIdx, n), M.getFarsiAyahAudioLocal(surahIdx, n), surahNames[surahIdx] .. " Ayat " .. n .. " (Farsi)", nil, afterOneRound)
else
afterOneRound()
end
end)
end
local function playAyah(n) playAyahRepeated(n, PS.ayahRepeat) end
if lastAyahProgress[surahIdx] and btnResumeAyah then
btnResumeAyah.onClick = function() playAyah(lastAyahProgress[surahIdx]) end
end
btnHifzMode.onClick = function()
hifzMode = not hifzMode
btnHifzMode.setText(hifzMode and "Hifz Mode: ON (ayat dikhayein)" or "Hifz Mode: OFF (ayat chhupayein)")
ayahList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, buildLabels(nil)))
Toast.makeText(activity, hifzMode and "Hifz Mode ON - ayat chhup gayi, yaad karke parhein." or "Hifz Mode OFF - ayat nazar aa rahi hai.", 0).show()
end
ayahList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, buildLabels(nil)))
ayahList.onItemClick = function(l, v, p, i) playAyah(i + 1) end
ayahList.onItemLongClick = function(l, v, p, i)
local n = i + 1
local ayahText = ayahTextCache[surahIdx] and ayahTextCache[surahIdx][n]
AlertDialog.Builder(activity).setTitle(surahNames[surahIdx] .. " - Ayat " .. n).setItems({"▶️ Play", "📋 Copy Text", "📤 Share Text", "💬 Share on WhatsApp", "👁 Ayat Dekhein (Hifz Reveal)", "❌ Cancel"}, {onClick=function(d, w)
if w == 0 then
playAyah(n)
elseif w == 1 then
if ayahText then
pcall(function() activity.getSystemService(Context.CLIPBOARD_SERVICE).setPrimaryClip(ClipData.newPlainText("Ayat", ayahText)) end)
Toast.makeText(activity, "Ayat text copied!", 0).show()
else
Toast.makeText(activity, "Ayat text abhi load nahi hui, thoda intezar karein.", 0).show()
end
elseif w == 2 then
if ayahText then
pcall(function()
local shareText = ayahText .. "\n\n(" .. surahNames[surahIdx] .. " " .. n .. ")"
local shareIntent = Intent(Intent.ACTION_SEND)
shareIntent.setType("text/plain")
shareIntent.putExtra(Intent.EXTRA_TEXT, shareText)
activity.startActivity(Intent.createChooser(shareIntent, "Share Ayat"))
end)
else
Toast.makeText(activity, "Ayat text abhi load nahi hui, thoda intezar karein.", 0).show()
end
elseif w == 3 then
V32.shareAyahWhatsApp(ayahText, surahNames[surahIdx] .. " " .. n)
elseif w == 4 then
if ayahText then
AlertDialog.Builder(activity).setTitle(surahNames[surahIdx] .. " - Ayat " .. n).setMessage(ayahText).setPositiveButton("OK", nil).show()
else
Toast.makeText(activity, "Ayat text abhi load nahi hui, thoda intezar karein.", 0).show()
end
end
end}).show()
return true
end
if autoPlayAyat then playAyah(autoPlayAyat) end
M.fetchSurahMeta(surahIdx, function(list, texts)
if screen == "ayahmode" and texts then
pcall(function() ayahList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, buildLabels(texts))) end)
end
end)
btnDownloadAllAyahs.onClick = function()
btnDownloadAllAyahs.setEnabled(false)
btnDownloadAllAyahs.setText("Downloading...")
local items = {}
for a=1, totalAyahs do
table.insert(items, {url=M.buildAyahUrl(surahIdx, a), path=M.getAyahAudioLocal(surahIdx, a)})
end
local totalItems = totalAyahs
if translationMode == "Urdu" then
for a=1, totalAyahs do
local uUrl, uPath = M.currentUrduAyahPair(surahIdx, a)
table.insert(items, {url=uUrl, path=uPath})
end
totalItems = totalAyahs * 2
elseif translationMode == "English" then
for a=1, totalAyahs do
table.insert(items, {url=M.buildEnglishAyahUrl(surahIdx, a), path=M.getEnglishAyahAudioLocal(surahIdx, a)})
end
totalItems = totalAyahs * 2
elseif translationMode == "Farsi" then
for a=1, totalAyahs do
table.insert(items, {url=M.buildFarsiAyahUrl(surahIdx, a), path=M.getFarsiAyahAudioLocal(surahIdx, a)})
end
totalItems = totalAyahs * 2
end
M.downloadSequentially(items, 1, 0, function(doneSoFar, idx)
if idx % 3 == 0 or idx == totalItems then
if screen == "ayahmode" then pcall(function() txtDownloadProgress.setText("Downloaded for offline: " .. doneSoFar .. " / " .. totalItems) end) end
end
end, function(done)
if screen == "ayahmode" then
pcall(function()
btnDownloadAllAyahs.setEnabled(true)
btnDownloadAllAyahs.setText("Download All Ayahs for Offline")
if done < totalItems then
Toast.makeText(activity, "Downloaded " .. done .. " / " .. totalItems .. ". Kuch fail hui - error: " .. lastDownloadError, 1).show()
else
Toast.makeText(activity, "Download complete: " .. done .. " / " .. totalItems .. " files saved for offline.", 1).show()
end
end)
end
end)
end
end
function showRukuMode(surahIdx)
screen = "rukumode"
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text=tr("Back"), contentDescription="Back to Surah player", onClick=function() showPlayer(surahIdx) end},
{TextView, text=surahNames[surahIdx] .. " - Ruku List", textSize="15sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, id="txtRukuStatus", text="Loading Ruku data from Al Quran Cloud...", textSize="12sp", textColor="#777777", padding="8dp"},
(lastRukuProgress[surahIdx] and {Button, id="btnResumeRuku", text="Resume Ruku " .. lastRukuProgress[surahIdx], textSize="13sp", backgroundColor="#FF8F00", textColor=-1, layout_margin="8dp"}) or {LinearLayout, orientation=0, layout_width=-1, layout_height=0},
{ListView, id="rukuList", layout_width=-1, layout_height=0, layout_weight=1}
})
M.applyWallpaper(mainLayout, bgColor)
if lastRukuProgress[surahIdx] and btnResumeRuku then
btnResumeRuku.onClick = function() showRukuPlayer(surahIdx, lastRukuProgress[surahIdx]) end
end
M.fetchSurahMeta(surahIdx, function(list, texts)
if screen ~= "rukumode" then return end
if not list then
pcall(function() txtRukuStatus.setText("Ruku data load nahi ho saki - internet check karein.") end)
return
end
pcall(function() txtRukuStatus.setText("Reciter: Mishary Alafasy. Tap a Ruku to play it (Ayat " .. list[1].startAyah .. " se shuru).") end)
local labels = {}
for i, r in ipairs(list) do table.insert(labels, "Ruku " .. i .. " (Ayat " .. r.startAyah .. "-" .. r.endAyah .. ")") end
rukuList.setAdapter(ArrayAdapter(activity, android.R.layout.simple_list_item_1, labels))
rukuList.onItemClick = function(l, v, p, i) showRukuPlayer(surahIdx, i + 1) end
end)
end
function showRukuPlayer(surahIdx, rukuIdx)
screen = "rukuplayer"
M.stopPlayer()
local bgColor, textColor = M.getThemeColors()
local list = rukuCache[surahIdx]
if not list or not list[rukuIdx] then showRukuMode(surahIdx) return end
local ruku = list[rukuIdx]
M.saveLastRukuProgress(surahIdx, rukuIdx)
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center", backgroundColor=bgColor,
{TextView, text=surahNames[surahIdx], textSize="22sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="5dp", textColor=appColorStr},
{TextView, text="Ruku " .. rukuIdx .. " of " .. #list .. " (Ayat " .. ruku.startAyah .. "-" .. ruku.endAyah .. ")", textSize="16sp", layout_marginBottom="20dp", textColor=textColor},
{TextView, id="txtRukuPlaying", text="Not playing", textSize="13sp", textColor="#777777", layout_marginBottom="20dp"},
{LinearLayout, orientation=0, gravity="center", layout_width=-1,
{Button, text="Prev Ruku", textSize="13sp", layout_weight=1, layout_margin="2dp", contentDescription="Previous Ruku", onClick=function() if rukuIdx > 1 then showRukuPlayer(surahIdx, rukuIdx-1) end end},
{Button, id="btnRukuPlayPause", text="Play Ruku", textSize="14sp", typeface=Typeface.DEFAULT_BOLD, layout_weight=1.5, layout_margin="2dp", contentDescription="Play this Ruku"},
{Button, text="Next Ruku", textSize="13sp", layout_weight=1, layout_margin="2dp", contentDescription="Next Ruku", onClick=function() if rukuIdx < #list then showRukuPlayer(surahIdx, rukuIdx+1) end end}
},
{Button, id="btnDownloadRuku", text="Download This Ruku for Offline", textSize="13sp", backgroundColor="#1976D2", textColor=-1, layout_marginTop="20dp"},
{TextView, id="txtRukuDlProgress", text="", textSize="12sp", textColor=appColorStr, layout_marginTop="8dp"},
{LinearLayout, orientation=0, gravity="center", layout_marginTop="30dp", layout_width=-1,
{Button, text=tr("Back"), layout_weight=1, contentDescription="Back to Ruku list", onClick=function() showRukuMode(surahIdx) end}
}
})
M.applyWallpaper(mainLayout, bgColor)
local isPlayingRuku = false
local currentAyahInRuku = ruku.startAyah
local function playRukuFrom(n)
if n > ruku.endAyah then
isPlayingRuku = false
pcall(function() txtRukuPlaying.setText("Ruku complete.") btnRukuPlayPause.setText("Play Ruku") end)
return
end
isPlayingRuku = true
currentAyahInRuku = n
pcall(function() txtRukuPlaying.setText("Playing Ayat " .. n .. " (Ruku range " .. ruku.startAyah .. "-" .. ruku.endAyah .. ")") btnRukuPlayPause.setText("Pause") end)
M.playReliable(M.buildAyahUrl(surahIdx, n), M.getAyahAudioLocal(surahIdx, n), surahNames[surahIdx] .. " Ayat " .. n, nil, function()
if translationMode == "Urdu" then
local uUrl, uPath = M.currentUrduAyahPair(surahIdx, n)
M.playReliable(uUrl, uPath, surahNames[surahIdx] .. " Ayat " .. n .. " (Urdu)", nil, function()
if screen == "rukuplayer" and isPlayingRuku then playRukuFrom(n + 1) end
end)
elseif translationMode == "English" then
M.playReliable(M.buildEnglishAyahUrl(surahIdx, n), M.getEnglishAyahAudioLocal(surahIdx, n), surahNames[surahIdx] .. " Ayat " .. n .. " (English)", nil, function()
if screen == "rukuplayer" and isPlayingRuku then playRukuFrom(n + 1) end
end)
elseif translationMode == "Farsi" then
M.playReliable(M.buildFarsiAyahUrl(surahIdx, n), M.getFarsiAyahAudioLocal(surahIdx, n), surahNames[surahIdx] .. " Ayat " .. n .. " (Farsi)", nil, function()
if screen == "rukuplayer" and isPlayingRuku then playRukuFrom(n + 1) end
end)
else
if screen == "rukuplayer" and isPlayingRuku then playRukuFrom(n + 1) end
end
end)
end
btnRukuPlayPause.onClick = function()
if duaMp then
pcall(function()
if duaMp.isPlaying() then
duaMp.pause()
isPlayingRuku = false
btnRukuPlayPause.setText("Play Ruku")
txtRukuPlaying.setText("Paused at Ayat " .. currentAyahInRuku)
else
duaMp.start()
isPlayingRuku = true
btnRukuPlayPause.setText("Pause")
txtRukuPlaying.setText("Playing Ayat " .. currentAyahInRuku .. " (Ruku range " .. ruku.startAyah .. "-" .. ruku.endAyah .. ")")
end
end)
else
playRukuFrom(currentAyahInRuku)
end
end
btnDownloadRuku.onClick = function()
btnDownloadRuku.setEnabled(false)
btnDownloadRuku.setText("Downloading...")
local total = ruku.endAyah - ruku.startAyah + 1
local items = {}
for a = ruku.startAyah, ruku.endAyah do
table.insert(items, {url=M.buildAyahUrl(surahIdx, a), path=M.getAyahAudioLocal(surahIdx, a)})
end
if translationMode == "Urdu" then
for a = ruku.startAyah, ruku.endAyah do
local uUrl, uPath = M.currentUrduAyahPair(surahIdx, a)
table.insert(items, {url=uUrl, path=uPath})
end
total = total * 2
elseif translationMode == "English" then
for a = ruku.startAyah, ruku.endAyah do
table.insert(items, {url=M.buildEnglishAyahUrl(surahIdx, a), path=M.getEnglishAyahAudioLocal(surahIdx, a)})
end
total = total * 2
elseif translationMode == "Farsi" then
for a = ruku.startAyah, ruku.endAyah do
table.insert(items, {url=M.buildFarsiAyahUrl(surahIdx, a), path=M.getFarsiAyahAudioLocal(surahIdx, a)})
end
total = total * 2
end
M.downloadSequentially(items, 1, 0, function(doneSoFar, idx)
if screen == "rukuplayer" then pcall(function() txtRukuDlProgress.setText("Downloaded: " .. doneSoFar .. " / " .. total) end) end
end, function(done)
if screen == "rukuplayer" then
pcall(function() btnDownloadRuku.setEnabled(true) btnDownloadRuku.setText("Download This Ruku for Offline") end)
Toast.makeText(activity, "Ruku download complete: " .. done .. " / " .. total, 1).show()
end
end)
end
end
function showReadingMode(index)
screen = "reading"
local surahName = surahNames[index]
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor=appColorStr, layout_width=-1, gravity="center_vertical",
{Button, text="⬅️", onClick=function() showPlayer(index) end},
{TextView, text=surahName, textSize="18sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1, layout_weight=1},
{Button, text="-", textSize="20sp", onClick=function() if readingFontSize > 12 then readingFontSize = readingFontSize - 2 prefs.edit().putInt("readingFontSize", readingFontSize).apply() showReadingMode(index) end end},
{Button, text="+", textSize="20sp", layout_marginLeft="5dp", onClick=function() if readingFontSize < 40 then readingFontSize = readingFontSize + 2 prefs.edit().putInt("readingFontSize", readingFontSize).apply() showReadingMode(index) end end}
},
{ScrollView, layout_width=-1, layout_height=-1, padding="15dp",
{LinearLayout, orientation=1, layout_width=-1, layout_height=-2,
{TextView, text="بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ", textSize=tostring(readingFontSize+4).."sp", typeface=Typeface.DEFAULT_BOLD, textColor=appColorStr, gravity="center", layout_marginBottom="20dp", layout_marginTop="10dp"},
{TextView, text="(Reading data from JSON will populate here dynamically. Currently showing test UI with adjustable font size. FontSize: "..readingFontSize..")", textSize=tostring(readingFontSize).."sp", textColor=textColor, gravity="center"}
}
}
})
M.applyWallpaper(mainLayout, bgColor)
end
function showPlayer(index)
screen = "player"
PS.v32ResumeDone = false
PS.externalPlayback=false PS.externalPreparing=false PS.externalPausePending=false
currentIndex = index
local surahName = surahNames[index]
M.saveLastPlayed(currentIndex, currentReciter)
local sID = string.format("%03d", index)
local reciterKey = slug(reciters[currentReciter].name)
local isUrdu = (translationMode == "Urdu")
local isHindi = (translationMode == "Hindi")
local isPunjabi = (translationMode == "Punjabi")
local isEnglish = (translationMode == "English")
local isSindhi = (translationMode == "Sindhi")
local v25OnlineUrl, v25FileName = M.buildV25WholeTrack(translationMode, index)
local fileName = v25FileName or (isUrdu and ("urdu_surah_"..sID..".mp3") or isHindi and ("hindi_surah_"..sID..".mp3") or isPunjabi and ("punjabi_surah_"..sID..".mp3") or isEnglish and ("english_surah_"..sID..".mp3") or isSindhi and ("sindhi_surah_"..sID..".mp3") or ("reciter_"..reciterKey.."_surah_"..sID..".mp3"))
local localFilePath = downloadDir .. fileName
if v25OnlineUrl and File(localFilePath).exists() and File(localFilePath).length()<1000 then pcall(function() File(localFilePath).delete() end) end
local onlineUrl = v25OnlineUrl or (isUrdu and M.buildUrduSurahUrl(index) or isHindi and M.buildHindiSurahUrl(index) or isPunjabi and M.buildPunjabiSurahUrl(index) or isEnglish and M.buildEnglishSurahUrl(index) or isSindhi and M.buildSindhiSurahUrl(index) or M.buildQuranUrl(currentReciter, index))
local selectedAudioLabel = (V25.modes[translationMode] and V25.modes[translationMode].label) or (isUrdu and "Urdu Tarjuma" or isHindi and "Hindi Tarjuma" or isPunjabi and "Punjabi Tarjuma" or isEnglish and "English Tarjuma" or isSindhi and "Sindhi Tarjuma" or reciters[currentReciter].name)
local playUrl = File(localFilePath).exists() and localFilePath or onlineUrl
local isDownloaded = File(localFilePath).exists()
local bgColor, textColor = M.getThemeColors()
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, padding="20dp", layout_width=-1, layout_height=-1, gravity="center", backgroundColor=bgColor,
{TextView, text=isDownloaded and "Offline Mode" or "Online Stream", textSize="14sp", layout_marginBottom="10dp", textColor=appColorStr},
{TextView, text=surahName, textSize="26sp", typeface=Typeface.DEFAULT_BOLD, layout_marginBottom="10dp", textColor=appColorStr},
{TextView, text="Reciter / Translation: " .. selectedAudioLabel, textSize="14sp", layout_marginBottom="20dp", textColor=textColor},
{TextView, id="txtSleepTimer", text="", textSize="14sp", textColor="#E91E63", layout_marginBottom="10dp", typeface=Typeface.DEFAULT_BOLD},
{Button, text="📖 Read Surah Text", textSize="14sp", layout_marginBottom="10dp", backgroundColor="#8E24AA", textColor=-1, onClick=function() showReadingMode(index) end},
{Button, text="Ayat-ba-Ayat Mode", textSize="14sp", layout_marginBottom="10dp", backgroundColor="#00695C", textColor=-1, onClick=function() showAyahByAyah(index) end},
{Button, text="Ruku Mode", textSize="14sp", layout_marginBottom="10dp", backgroundColor="#6A1B9A", textColor=-1, onClick=function() showRukuMode(index) end},
{Button, text="Word-by-Word (Hifz)", textSize="14sp", layout_marginBottom="20dp", backgroundColor="#B71C1C", textColor=-1, contentDescription="Word by word memorization mode", onClick=function() showWbwStartDialog(index) end},
{SeekBar, id="skBar", layout_width=-1, layout_marginBottom="10dp"},
{LinearLayout, orientation=0, gravity="center_vertical", layout_width=-1, layout_marginBottom="6dp",
{TextView, text="Speed:", textSize="13sp", textColor=textColor, layout_marginRight="6dp"},
{Spinner, id="playerSpeedSpinner", layout_width=0, layout_weight=1},
{TextView, text="Repeat:", textSize="13sp", textColor=textColor, layout_marginLeft="8dp", layout_marginRight="6dp"},
{Spinner, id="playerRepeatSpinner", layout_width=0, layout_weight=1}
},
{LinearLayout, orientation=0, gravity="center", layout_width=-1,
{Button, text="⏮", textSize="14sp", layout_weight=1, layout_margin="2dp", onClick=function() safeRun("playPrevSurah", playPrevSurah) end},
{Button, text="⏪ "..seekSeconds.."s", textSize="16sp", layout_weight=1, layout_margin="2dp", onClick=function() safeRun("seekRewind", seekRewind) end},
{Button, id="btnPlayPause", text="▶ " .. tr("Play"), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_weight=1.5, layout_margin="2dp", onClick=function() safeRun("togglePlayPause", togglePlayPause) end},
{Button, text=seekSeconds.."s ⏩", textSize="16sp", layout_weight=1, layout_margin="2dp", onClick=function() safeRun("seekForward", seekForward) end},
{Button, text="⏭", textSize="14sp", layout_weight=1, layout_margin="2dp", onClick=function() safeRun("playNextSurah", playNextSurah) end}
},
{Button, id="btnDownload", text=isDownloaded and "🗑 Delete Offline" or "⬇️ Download Surah", textSize="14sp", layout_width=-1, layout_marginTop="20dp", backgroundColor=isDownloaded and "#C62828" or "#1976D2", textColor=-1},
{LinearLayout, orientation=0, gravity="center", layout_marginTop="30dp", layout_width=-1,
{Button, text="Back to List", layout_weight=1, layout_marginRight="10dp", onClick=function() safeRun("showSurahList", showSurahList) end},
{Button, text="Exit App", layout_weight=1, backgroundColor="#C62828", textColor=-1, onClick=function() activity.finish() end}
}
})
M.applyWallpaper(mainLayout, bgColor)
btnDownload.onClick = function() if File(localFilePath).exists() then confirmDelete(localFilePath, function() showPlayer(currentIndex) end) else downloadSurah(onlineUrl, fileName, surahName .. " (" .. selectedAudioLabel .. ")") end end
do
local speedLabels = {"0.75x", "1.0x (Normal)", "1.25x", "1.5x", "2.0x"}
local speedValues = {0.75, 1.0, 1.25, 1.5, 2.0}
local speedIndex = 1
for i,v in ipairs(speedValues) do if math.abs(v - PS.speed) < 0.01 then speedIndex = i - 1 break end end
playerSpeedSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, speedLabels))
playerSpeedSpinner.setSelection(speedIndex)
playerSpeedSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id)
savePlaybackSpeed(speedValues[pos+1])
if mp then applyPlaybackSpeed(mp) end
if duaMp then applyPlaybackSpeed(duaMp) end
end})
local repLabels = {"1x", "2x", "3x", "5x", "Loop"}
local repValues = {1, 2, 3, 5, 0}
local repIndex = 0
for i,v in ipairs(repValues) do if v == PS.surahRepeat then repIndex = i - 1 break end end
playerRepeatSpinner.setAdapter(ArrayAdapter(activity, android.R.layout.simple_spinner_dropdown_item, repLabels))
playerRepeatSpinner.setSelection(repIndex)
playerRepeatSpinner.setOnItemSelectedListener(AdapterView.OnItemSelectedListener{onItemSelected=function(p,v,pos,id)
saveSurahRepeatCount(repValues[pos+1])
PS.surahRepeatRem = PS.surahRepeat
end})
end
PS.surahRepeatRem = PS.surahRepeat
if v25OnlineUrl then
PS.externalPlayback=true
PS.externalPreparing=true PS.externalPausePending=false
PS.externalUrl=onlineUrl PS.externalPath=localFilePath PS.externalLabel=selectedAudioLabel
PS.surahRepeatRem=PS.surahRepeat
local function refreshExternalPlayer()
if screen~="player" or not duaMp then return end
pcall(function()
PS.externalPreparing=false
applyPlaybackSpeed(duaMp)
if PS.externalPausePending then
PS.externalPausePending=false
pcall(function() if duaMp.isPlaying() then duaMp.pause() end end)
elseif not duaMp.isPlaying() then
pcall(function() duaMp.start() end)
end
local dur=duaMp.getDuration()
if dur>0 then skBar.setMax(dur); skBar.setProgress(duaMp.getCurrentPosition()) end
pcall(function()
if not PS.v32ResumeDone then
PS.v32ResumeDone = true
local resumeMs = V32.resumePositionFor(index)
if resumeMs > 0 and dur > 0 and resumeMs < dur - 5000 then duaMp.seekTo(resumeMs) end
end
end)
if btnPlayPause then btnPlayPause.setText(duaMp.isPlaying() and ("⏸ "..tr("Pause")) or ("▶ "..tr("Play"))) end
M.showPlaybackNotification(surahName,"Translation: "..selectedAudioLabel)
end)
updateTask=Runnable({run=function()
if screen=="player" and PS.externalPlayback and duaMp then
pcall(function() if duaMp.isPlaying() then skBar.setProgress(duaMp.getCurrentPosition()) V32.saveResumePosition(index, duaMp.getCurrentPosition()) end end)
handler.postDelayed(updateTask,1000)
end
end})
handler.post(updateTask)
end
local playAgain
playAgain=function()
PS.externalPreparing=true
M.playReliable(playUrl,localFilePath,surahName.." ("..selectedAudioLabel..")",refreshExternalPlayer,function()
completedSurahs[index]=true M.saveCompletedSurahs()
if PS.surahRepeat==0 then
playAgain()
elseif PS.surahRepeatRem>1 then
PS.surahRepeatRem=PS.surahRepeatRem-1
playAgain()
else
PS.surahRepeatRem=PS.surahRepeat
if autoNextMode and currentIndex<#surahNames then playNextSurah()
else
M.stopPlayer(function()
PS.externalPlayback=true
if btnPlayPause then btnPlayPause.setText("▶ "..tr("Play")) end
end)
end
end
end)
end
playAgain()
skBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(b,pos,fromUser) if fromUser and duaMp then pcall(function() duaMp.seekTo(pos) end) end end})
else
PS.externalPlayback=false PS.externalUrl=nil PS.externalPath=nil PS.externalLabel=nil
M.stopPlayer(function()
playerReady = false
playIntentPending = false
mp = MediaPlayer()
pcall(function() mp.setWakeMode(activity, PowerManager.PARTIAL_WAKE_LOCK) end)
local dsOk,dsErr=pcall(function() mp.setDataSource(playUrl); mp.prepareAsync() end)
if not dsOk then
pcall(function() if mp then mp.release() end end); mp=nil
if v25OnlineUrl then
PS.externalPlayback=true
M.playReliable(playUrl,localFilePath,surahName.." ("..selectedAudioLabel..")",nil,nil)
return
end
Toast.makeText(activity,"Audio source could not be opened: "..tostring(dsErr),1).show()
return
end
mp.setOnErrorListener(MediaPlayer.OnErrorListener{onError=function(p, w, e) if v25OnlineUrl then
pcall(function() if mp then mp.release() end end); mp=nil
PS.externalPlayback=true
M.playReliable(onlineUrl,localFilePath,surahName.." ("..selectedAudioLabel..")",nil,nil)
else Toast.makeText(activity, "Audio error.", 0).show() end
if btnPlayPause then btnPlayPause.setText("▶ " .. tr("Play")) end return true end})
mp.setOnPreparedListener(MediaPlayer.OnPreparedListener{onPrepared=function(p)
applyPlaybackSpeed(p)
skBar.setMax(p.getDuration())
pcall(function()
local resumeMs = V32.resumePositionFor(index)
if resumeMs > 0 and resumeMs < p.getDuration() - 5000 then
p.seekTo(resumeMs)
skBar.setProgress(resumeMs)
Toast.makeText(activity, "Resume: " .. ft(resumeMs) .. " se shuru kiya.", 0).show()
end
end)
playerReady = true
if playIntentPending then
playIntentPending = false
pcall(function() p.start() end)
pcall(function() if btnPlayPause then btnPlayPause.setText("⏸ " .. tr("Pause")) end end)
M.startSleepTimer()
else
pcall(function() if p.isPlaying() then p.pause() end end)
end
updateTask = Runnable({run = function()
if mp and mp.isPlaying() then
skBar.setProgress(mp.getCurrentPosition())
V32.saveResumePosition(index, mp.getCurrentPosition())
if targetSleepTime > 0 then
local diff = targetSleepTime - os.time()
if diff > 0 then
local min = math.floor(diff / 60)
local sec = diff % 60
txtSleepTimer.setText(string.format("💤 Auto-stop in: %02d:%02d", min, sec))
else
txtSleepTimer.setText("")
end
else
txtSleepTimer.setText("")
end
end
handler.postDelayed(updateTask, 1000)
end})
handler.post(updateTask)
end})
mp.setOnCompletionListener(MediaPlayer.OnCompletionListener{onCompletion=function()
completedSurahs[index] = true
M.saveCompletedSurahs()
if PS.surahRepeat == 0 then
pcall(function() if mp then mp.seekTo(0) mp.start() end end)
return
end
if PS.surahRepeatRem > 1 then
PS.surahRepeatRem = PS.surahRepeatRem - 1
pcall(function() if mp then mp.seekTo(0) mp.start() end end)
return
end
PS.surahRepeatRem = PS.surahRepeat
if autoNextMode then playNextSurah() else btnPlayPause.setText("▶ " .. tr("Play")) M.cancelNotification() end
end})
skBar.setOnSeekBarChangeListener(SeekBar.OnSeekBarChangeListener{onProgressChanged=function(s, p, f) if f and mp then mp.seekTo(p) end end})
end)
end
end
function onPause() end
function onStop() end
function onDestroy()
pcall(function() M.stopPlayer() end)
pcall(function() M.cancelNotification() end)
pcall(function() wbwStopAudio() end)
end
function onKeyDown(keyCode, event)
if keyCode == 4 then
if screen == "player" then showSurahList() return true
elseif screen == "names" then showMore() return true
elseif screen == "asmanabi" then showMore() return true
elseif screen == "feedback" or screen == "about" then showSettings() return true
elseif screen == "dailyduas" then showHome() return true
elseif screen == "more" then showHome() return true
elseif screen == "azan" then showMore() return true
elseif screen == "azanplayer" or screen == "azanschedule" then showAzan() return true
elseif screen == "progresstracker" or screen == "storagemanager" then showMore() return true
elseif screen == "duaplayer" then showDailyDuas() return true
elseif screen == "para" then showMore() return true
elseif screen == "parasurahs" then showPara() return true
elseif screen == "reading" then showPlayer(currentIndex) return true
elseif screen == "ayahmode" then showPlayer(currentIndex) return true
elseif screen == "rukumode" then showPlayer(currentIndex) return true
elseif screen == "rukuplayer" then showRukuMode(currentIndex) return true
elseif screen == "wbwmode" then wbwStopAudio() showPlayer(WBW.surahIdx) return true
elseif screen == "surahlist" then showHome() return true
elseif screen == "fullquranlist" then showMore() return true
elseif screen == "fullquranplayer" then showFullQuranScreen() return true
elseif screen == "hadithlist" then showMore() return true
elseif screen == "hadithplayer" then showHadithScreen() return true
elseif screen == "israrlist" then showMore() return true
elseif screen == "israrplayer" then showIsrarTafseerScreen() return true
elseif screen == "nawawilist" then showMore() return true
elseif screen == "nawawiplayer" then showNawawiScreen() return true
elseif screen == "settings" or screen == "tasbeeh" or screen == "bookmarks" then showMore() return true end
end
return false
end
local function registerStartupReceivers()
pcall(function() activity.registerReceiver(IntentFilter("quran_majeed_playpause")) end)
pcall(function() for _,pr in ipairs(AZAN_PRAYERS) do M.registerCityAzanReceiver(pr.key) end; scheduleCityAzans() end)
pcall(function() V32.scheduleDailyAyah() end)
end
function onActivityResult(requestCode, resultCode, data)
if requestCode==2606 and resultCode==Activity.RESULT_OK and data then
pcall(function()
local spoken=data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
if spoken and spoken.size()>0 and etHomeSearch then
etHomeSearch.setText(tostring(spoken.get(0)))
etHomeSearch.setSelection(etHomeSearch.length())
end
end)
end
end
function onReceive(context, intent)
pcall(function()
local action = intent.getAction()
if action == "quran_majeed_daily_ayah" then
V32.showDailyAyahNotification()
V32.scheduleDailyAyah()
end
local azanPrayer=action and action:match("^quran_majeed_city_azan_(%a+)$")
if azanPrayer then
local trackIndex=prefs.getInt("cityAzanTrack_"..azanPrayer,prefs.getInt("azanDefaultTrack",1))
local track=AZAN_TRACKS[trackIndex]
if track then
local path=M.getAzanLocalPath(trackIndex)
M.playReliable(track.url,path,"Azan "..azanPrayer,function()
M.showPlaybackNotification("Azan - "..azanPrayer,savedCity..", "..savedCountry.." | "..track.name)
end,function() M.cancelNotification() end)
end
pcall(function() scheduleCityAzans() end)
elseif action == "quran_majeed_playpause" then
if mp then
if mp.isPlaying() then
mp.pause()
pcall(function() if btnPlayPause then btnPlayPause.setText("▶ " .. tr("Play")) end end)
else
mp.start()
pcall(function() if btnPlayPause then btnPlayPause.setText("⏸ " .. tr("Pause")) end end)
end
pcall(function() M.showPlaybackNotification(surahNames[currentIndex] or "Quran Majeed", "Reciter: " .. (reciters[currentReciter] and reciters[currentReciter].name or "")) end)
elseif duaMp then
if duaMp.isPlaying() then duaMp.pause() else duaMp.start() end
end
end
end)
end
function onRequestPermissionsResult(requestCode, permissions, grantResults)
end
local function requestStoragePermissionDeferred()
if prefs.getString("lastPermAskDate", "") == os.date("%Y-%m-%d") then return end
pcall(function() prefs.edit().putString("lastPermAskDate", os.date("%Y-%m-%d")).apply() end)
pcall(function()
if Build.VERSION.SDK_INT >= 23 then
local writePerm = "android.permission.WRITE_EXTERNAL_STORAGE"
local readPerm  = "android.permission.READ_EXTERNAL_STORAGE"
if activity.checkSelfPermission(writePerm) ~= 0 or activity.checkSelfPermission(readPerm) ~= 0 then
local perms = luajava.newArray("java.lang.String", 2)
perms[0] = writePerm
perms[1] = readPerm
activity.requestPermissions(perms, 1001)
end
end
end)
end
V25.urduBookTracks = {}
function V25.buildBookTracks()
local t, base = {}, "https://archive.org/download/"
local function pnames(pat, nf, off)
local o = {}
for k = 1, nf do o[#o + 1] = string.format(pat, k + (off or 0)) end
return o
end
local function ssplit(str)
local o = {}
local pos = 1
while true do
local n = str:find("|", pos, true)
if not n then o[#o + 1] = str:sub(pos) break end
o[#o + 1] = str:sub(pos, n - 1)
pos = n + 1
end
return o
end
local SRCS = {hindi = M.hindiTranslationFiles, urdu = M.urduTranslationFiles}
V25.loadBooks()
for _, b in ipairs(V25.BOOKS) do
local rest = {}
if b.d then
rest = ssplit(b.d)
if b.pp or b.ss then for i, xn in ipairs(rest) do rest[i] = (b.pp or "") .. xn .. (b.ss or "") end end
elseif b.f then rest = b.f
elseif b.r then rest = SRCS[b.r]()
elseif b.p then rest = pnames(b.p, b.nf, b.off)
elseif b.q then
local qs = ssplit(b.q)
for k = 1, b.nf do if qs[k] ~= "" then rest[k] = string.format(b.qp, k) .. qs[k] .. ".mp3" end end
elseif b.u then
local us = ssplit(b.u)
for k = 1, b.nf do rest[k] = string.format("%03d", k) .. us[k] .. (b.h64 and "_64kb.mp3" or ".mp3") end
elseif b.uh then for _, xn in ipairs(SRCS.hindi()) do rest[#rest + 1] = xn:gsub("%.mp3$", "_64kb.mp3") end
elseif b.nf then rest = pnames("%03d.mp3", b.nf) end
if b.o then for _, pair in ipairs(ssplit(b.o)) do local oi, on = pair:match("^(%d+)=(.+)$") rest[tonumber(oi)] = on end end
if b.cp and b.oc then for nn in b.oc:gmatch("%d+") do local oi = tonumber(nn) rest[oi] = string.format(b.cp, oi) end end
local names = {}
if b.x then for _, xn in ipairs(b.x) do names[#names + 1] = xn end end
for _, xn in ipairs(rest) do if xn ~= "" then names[#names + 1] = xn end end
if b.x2 then for _, xn in ipairs(b.x2) do names[#names + 1] = xn end end
local n = #names
for k = 1, n do
local f = names[k]
t[#t + 1] = {book = b.n, lang = b.l, grp = b.g or b.l or "Urdu", cat = b.c or "book", title = (b.t and ("Surah " .. k .. " of " .. n)) or ((k + (b.off or 0)) .. ". " .. V25.cleanName(f)),
en = b.l .. " - Part " .. (k + (b.off or 0)) .. "/" .. (n + (b.off or 0)),
audio = base .. b.i .. "/" .. urlEncodeBytes((b.ow and (f:sub(-4) == ".mp3" and f or (f .. ((b.ow2 and b.ow2:find("," .. k .. ",", 1, true)) and "-owaisQadri-owaisQadri.mp3" or "-owaisQadri.mp3")))) or f), src = "archive.org (" .. b.i .. ")",
cacheKey = "bk_" .. b.s .. "_" .. string.format("%03d", k)}
end
end
V25.urduBookTracks = t
end
-- Tracks are built lazily on first Books/Naats/Bayanat/Search open,
-- not at startup, so the tool opens fast.
function V25.ensureBookTracks()
-- v3.2.4: sirf ek dafa build. Pehle khaali hone par cache saaf karke
-- dobara poora build + download hota tha, jo screen freeze karta tha.
if not V25.urduBookTracks or #V25.urduBookTracks == 0 then V25.buildBookTracks() end
end
function V25.bookLangRank(lg)
local r = {Urdu=1, Hindi=2, English=3, Arabic=4, Punjabi=5, Chinese=6}
return r[lg] or 9
end
function V25.bookLangList()
local order, seen, out = {}, {}, {}
for _, t in ipairs(V25.urduBookTracks or {}) do
if (t.cat or "book") == "book" then
local lg = t.lang or "Urdu"
if not seen[lg] then seen[lg] = true table.insert(order, lg) end
end
end
table.sort(order, function(a, b)
local ra, rb = V25.bookLangRank(a), V25.bookLangRank(b)
if ra ~= rb then return ra < rb end
return tostring(a) < tostring(b)
end)
for _, lg in ipairs(order) do
local books, bseen, parts = {}, {}, 0
for _, t in ipairs(V25.urduBookTracks or {}) do
if (t.lang or "Urdu") == lg and (t.cat or "book") == "book" then
parts = parts + 1
if not bseen[t.book] then bseen[t.book] = true table.insert(books, t.book) end
end
end
table.insert(out, {lang = lg, books = books, nbooks = #books, parts = parts})
end
return out
end
function V25.booksOfLang(lg)
local books, seen = {}, {}
for _, t in ipairs(V25.urduBookTracks or {}) do
if (t.lang or "Urdu") == lg and (t.cat or "book") == "book" and not seen[t.book] then
seen[t.book] = true table.insert(books, t.book)
end
end
return books
end
function V25.bookPartsCount(b)
local n = 0
for _, t in ipairs(V25.urduBookTracks or {}) do if t.book == b then n = n + 1 end end
return n
end
function showBookLangScreen(lg)
screen = "booklang"
M.stopPlayer()
duaListOverride = nil
V25.duaBackFn = nil
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00897B", layout_width=-1, gravity="center_vertical",
{Button, text="< Languages", onClick=function() safeRun("backToLangs", showUrduBooks) end},
{TextView, text="📚 " .. tostring(lg) .. " Books", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Kisi bhi kitaab par tap karein - uske saare parts khul jayenge. Player Poora Quran jaisa hai: play/pause, seek, speed, download aur offline (.mp3).", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="booksBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
local books = V25.booksOfLang(lg)
if #books == 0 then V25.uiRow(booksBox, "Koi kitaab available nahi", "", function() end) return end
for _, bk in ipairs(books) do
local n = V25.bookPartsCount(bk)
V25.uiRow(booksBox, "📖 " .. tostring(bk), tostring(n) .. " parts - tap karein", function() showUrduBookEpisodes(bk) end)
end
end)
if not ok then showErrorDialog("Books screen error", err) end
end
function V25.urduBookEps(b)
local e = {}
for _, t in ipairs(V25.urduBookTracks or {}) do if t.book == b then table.insert(e, t) end end
return e
end
function V25.uiRow(box, title, sub, fn)
local tv = TextView(activity)
tv.setText(tostring(title or "") .. ((sub and sub ~= "") and ("\n" .. tostring(sub)) or ""))
tv.setTextSize(15)
pcall(function() tv.setPadding(24, 26, 24, 26) end)
pcall(function() tv.setBackgroundColor(570425344) end)
pcall(function() local lp = LinearLayout.LayoutParams(-1, -2) lp.setMargins(12, 7, 12, 7) tv.setLayoutParams(lp) end)
pcall(function() local tc = V25.safeTextColor(V25.uiTextColor) if tc then tv.setTextColor(tc) end end)
tv.setOnClickListener(function() safeRun(tostring(title or "row"), fn) end)
box.addView(tv)
return tv
end
function showUrduBooks()
V25.ensureBookTracks()
screen = "urdubooks"
M.stopPlayer()
duaListOverride = nil
V25.duaBackFn = nil
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00897B", layout_width=-1, gravity="center_vertical",
{Button, text="< Back", onClick=function() safeRun("backToHome", showHome) end},
{TextView, text="📚 Islam Books", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Islamic kitaabein - Urdu / English / Arabic. Quran ke surah-wise tarjume (25+ aawazein) ab Quran player ke Translations mein hain. Naatein aur Bayanat More menu mein hain.", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="langBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
local langs = V25.bookLangList()
if #langs == 0 then V25.uiRow(langBox, "Koi kitaab available nahi", "", function() end) return end
for _, it in ipairs(langs) do
V25.uiRow(langBox, "🌍 " .. tostring(it.lang) .. " (" .. tostring(it.nbooks) .. " kitaabein)",
tostring(it.parts) .. " parts - tap karein", function() showBookLangScreen(it.lang) end)
end
end)
if not ok then showErrorDialog("Islam Books screen error", err) end
end
function showBookCatScreen(cat)
V25.ensureBookTracks()
screen = "bookcat"
M.stopPlayer()
duaListOverride = nil
V25.duaBackFn = nil
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
local catName = (cat == "naat") and "Naats (55 Collections)" or "Bayanat (41 Collections)"
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00897B", layout_width=-1, gravity="center_vertical",
{Button, text="< More", onClick=function() safeRun("backToMore", showMore) end},
{TextView, text="📖 " .. catName, textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Kisi bhi collection par tap karein - Player Poora Quran jaisa: play/pause, seek, speed, download, offline (.mp3).", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="booksBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
local groups, gseen, gcount, gcoll = {}, {}, {}, {}
for _, t in ipairs(V25.urduBookTracks or {}) do
if t.cat == cat then
local g = t.grp or t.lang or "Urdu"
if not gseen[g] then gseen[g] = true table.insert(groups, g) gcount[g] = 0 gcoll[g] = {} end
gcount[g] = gcount[g] + 1
gcoll[g][t.book] = true
end
end
table.sort(groups)
if #groups == 0 then V25.uiRow(booksBox, "Koi audio available nahi", "", function() end) return end
for _, g in ipairs(groups) do
local nc = 0 for _ in pairs(gcoll[g]) do nc = nc + 1 end
V25.uiRow(booksBox, "🗂 " .. tostring(g) .. " Category", tostring(nc) .. " collections, " .. tostring(gcount[g]) .. " tracks - tap karein", function() showBookGroupScreen(cat, g) end)
end
end)
if not ok then showErrorDialog("Category screen error", err) end
end

function showBookGroupScreen(cat, grp)
screen = "bookgroup"
M.stopPlayer()
duaListOverride = nil
V25.duaBackFn = nil
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00897B", layout_width=-1, gravity="center_vertical",
{Button, text="< Categories", onClick=function() safeRun("backToCats", function() showBookCatScreen(cat) end) end},
{TextView, text="🗂 " .. tostring(grp), textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text="Kisi bhi collection par tap karein.", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="booksBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
local books, seen = {}, {}
for _, t in ipairs(V25.urduBookTracks or {}) do
if t.cat == cat and (t.grp or t.lang) == grp and not seen[t.book] then seen[t.book] = true table.insert(books, t.book) end
end
for _, bk in ipairs(books) do
local n = V25.bookPartsCount(bk)
V25.uiRow(booksBox, "📖 " .. tostring(bk), tostring(n) .. " parts - tap karein", function() showUrduBookEpisodes(bk) end)
end
end)
if not ok then showErrorDialog("Category screen error", err) end
end
function showUrduBookEpisodes(b)
screen = "urdubookeps"
M.stopPlayer()
V25.currentBook = b
local eps = V25.urduBookEps(b)
duaListOverride = eps
V25.duaBackFn = function() duaListOverride = nil showUrduBookEpisodes(V25.currentBook) end
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00897B", layout_width=-1, gravity="center_vertical",
{Button, text="< Books", onClick=function() safeRun("backToBooks", showUrduBooks) end},
{TextView, text="📖 " .. tostring(b), textSize="15sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{TextView, text=tostring(#eps) .. " episodes - kisi bhi episode par tap karein.", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="epsBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
for i, t in ipairs(eps) do
V25.uiRow(epsBox, tostring(i) .. ". " .. tostring(t.title), "Tap karein - play / download / offline",
(function(ix) return function() safeRun("playBookEp", function() showDuaPlayer(ix) end) end end)(i))
end
end)
if not ok then showErrorDialog("Episodes screen error", err) end
end
function showAdvancedSearch()
screen = "advsearch"
M.stopPlayer()
duaListOverride = nil
local ok, err = pcall(function()
local bgColor, textColor = M.getThemeColors()
V25.uiTextColor = textColor
activity.setContentView(loadlayout{
LinearLayout, id="mainLayout", orientation=1, layout_width=-1, layout_height=-1, backgroundColor=bgColor,
{LinearLayout, orientation=0, padding="10dp", backgroundColor="#00695C", layout_width=-1, gravity="center_vertical",
{Button, text="< Back", onClick=function() safeRun("backHome2", showHome) end},
{TextView, text="🔎 Advanced Search", textSize="16sp", typeface=Typeface.DEFAULT_BOLD, layout_marginLeft="10dp", textColor=-1}
},
{LinearLayout, orientation=0, padding="8dp", layout_width=-1, gravity="center_vertical",
{EditText, id="advQuery", hint="Surah, Dua, Kalma, Kitaab, Episode...", layout_weight=1, singleLine=true, textColor=textColor, hintTextColor="#888888"},
{Button, id="advGo", text="Search", layout_marginLeft="6dp"}
},
{TextView, id="advCount", text="Likhein aur Search dabayein", textSize="12sp", textColor=textColor, padding="10dp"},
{ScrollView, layout_width=-1, layout_height=0, layout_weight=1,
{LinearLayout, id="advBox", orientation=1, layout_width=-1, layout_height=-2}
}
})
M.applyWallpaper(mainLayout, bgColor)
advGo.onClick = function() safeRun("advRun", function() V25.advSearchRun(advQuery.getText().toString()) end) end
pcall(function() advQuery.setOnEditorActionListener(function(v, a, e) safeRun("advRun2", function() V25.advSearchRun(advQuery.getText().toString()) end) return true end) end)
end)
if not ok then showErrorDialog("Advanced Search screen error", err) end
end
function V25.advSearchRun(q)
local box = advBox
if not box then return end
pcall(function() box.removeAllViews() end)
local qn = V25.norm(q)
if qn == "" then if advCount then advCount.setText("Kuch likhein (Surah, Dua, Kalma, Kitaab)...") end return end
local n = 0
local function add(tt, sb, fn) n = n + 1 V25.uiRow(box, tt, sb, fn) end
pcall(function()
for i = 1, #surahNames do
if V25.norm(surahNames[i]):find(qn, 1, true) then
add("📗 Surah " .. i .. ": " .. tostring(surahNames[i]), "Poora Quran player kholain", (function(ix) return function() showPlayer(ix) end end)(i))
end
end
end)
pcall(function() if not audioDuasCache and M.buildAudioDuasList then audioDuasCache = M.buildAudioDuasList() end end)
pcall(function()
if audioDuasCache then
for i, d in ipairs(audioDuasCache) do
local hay = tostring(d.title or "") .. " " .. tostring(d.cat or "") .. " " .. tostring(d.en or "") .. " " .. tostring(d.ur or "")
if V25.norm(hay):find(qn, 1, true) then
add("🔊 " .. tostring(d.title), tostring(d.cat or ""), (function(ix) return function() duaListOverride = nil showDuaPlayer(ix) end end)(i))
end
end
end
end)
pcall(function()
V25.ensureBookTracks()
for _, t in ipairs(V25.urduBookTracks or {}) do
local hay = tostring(t.book or "") .. " " .. tostring(t.title or "")
if V25.norm(hay):find(qn, 1, true) then
add("📖 " .. tostring(t.title), "Kitaab: " .. tostring(t.book), (function(bk) return function() showUrduBookEpisodes(bk) end end)(t.book))
end
end
end)
pcall(function()
if reciters then
for _, r in ipairs(reciters) do
local nm = tostring(type(r) == "table" and (r.name or r[1] or "") or r)
if nm ~= "" and V25.norm(nm):find(qn, 1, true) then
add("🎙️ " .. nm, "Qari - Poora Quran screen kholein", function() safeRun("openFQ", showFullQuranScreen) end)
end
end
end
end)
if advCount then
if n == 0 then advCount.setText("Kuch nahi mila: " .. tostring(q)) else advCount.setText(tostring(n) .. " nataij mil gaye (tap karein)") end
end
end
-- v3.2.8: saare background kaam Home khulne ke BAAD, alag alag waqt
-- par, ek ek karke. Koi network/alarm/permission kaam open ko nahi rokega.
local function deferStartupJobs()
handler.postDelayed(function() pcall(ensureQuranDirs) end, 3000)
handler.postDelayed(function() pcall(registerStartupReceivers) end, 5000)
handler.postDelayed(function() pcall(requestStoragePermissionDeferred) end, 12000)
handler.postDelayed(function()
if lastPrayerFetchDate ~= M.todayDateString() and savedCity ~= "" and savedCountry ~= "" then
M.fetchPrayerTimes(savedCity, savedCountry, function(ok)
if ok and screen == "home" then pcall(function() if txtNextPrayer then txtNextPrayer.setText(V32.countdownText()) end end) end
end)
end
end, 20000)
handler.postDelayed(function() pcall(M.refreshRecitersBackground) end, 35000)
handler.postDelayed(function() pcall(V25.refreshDataBackground) end, 55000)
end
safeRun("App start - Home screen", showHome)
pcall(function()
local _now = luajava.bindClass("java.lang.System").currentTimeMillis()
if _v326T0 > 0 then prefs.edit().putString("lastStartupHomeMs", tostring(_now - _v326T0)).apply() end
end)
pcall(function() V32.checkWhatsNew() end)
deferStartupJobs()
end
local function _v328Start()
local _ok, _err = pcall(V25_mainInit)
if not _ok then
pcall(function()
activity.setContentView(loadlayout{
LinearLayout, orientation=1, layout_width=-1, layout_height=-1, gravity="center", padding="24dp", backgroundColor="#FFFFFF",
{TextView, text="Quran Majeed v3.2.9", textSize="24sp", typeface=Typeface.DEFAULT_BOLD, gravity="center", textColor="#1B5E20", contentDescription="Quran Majeed, version 3.2.9"},
{TextView, text="Sorry, the tool could not open. Please turn internet on, close the tool and open it again. If it still does not open, send this error to the developer.", textSize="16sp", gravity="center", layout_marginTop="12dp", textColor="#000000"},
{TextView, text=tostring(_err), textSize="13sp", gravity="center", layout_marginTop="12dp", textColor="#B71C1C"}
})
end)
end
end
if _v326Handler then
_v326Handler.postDelayed(_v328Start, 60)
else
_v328Start()
end
