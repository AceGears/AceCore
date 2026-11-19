# Tests acecore_compat.rb (engine compatibility preload) against mock mkxp-z modules.
# Run: ruby app/src/test/ruby/compat_test.rb
require 'tmpdir'
COMPAT = File.expand_path('../../main/assets/acecore/rgss/acecore_compat.rb', __dir__)
game = Dir.mktmpdir
Dir.mkdir(File.join(game, 'Data')); File.write(File.join(game, 'Data', 'Scripts.rxdata'), '')
module Graphics
  @fixed = true; @int = false; @last = true; @updates = 0
  class << self
    attr_accessor :fixed_aspect_ratio, :integer_scaling, :last_mile_scaling, :smooth_scaling, :acearcade_area, :updates
    def width = 512
    def height = 384
    def update = (@updates += 1)
  end
end
DISPLAY_TMP = File.join(Dir.mktmpdir, 'display.json')
module Kernel
  def load_data(name) = "data:#{name}"
  private :load_data
end
$scene = nil
# Like the Android engine: times in whole microseconds (upstream mkxp-z >= 2.4.2 uses Float seconds).
$fake_us = 5_000_000
module System
  def self.platform; "Android"; end
  def self.delta; $fake_us; end
  def self.uptime; $fake_us; end
  # Like PhysFS 3.2: a mount point of "." or one with "\\" is an illegal filename.
  def self.mount(path, mp = nil, reload = true)
    raise "PHYSFSError: Failed to mount #{path} (filename is illegal or insecure)" if mp.is_a?(String) && (mp == "." || mp.include?("\\"))
    ($mounts ||= []) << [path, mp, reload]; path
  end
end
module Input
  def self.time?(button); 30_000; end
end
class << Graphics
  def delta = 16_667
end
module Audio; def self.bgm_play(*a); end; end
RUBY_LIB_TMP = Dir.mktmpdir; File.write(File.join(RUBY_LIB_TMP, 'rbconfig.rb'), '# test')
module AceCoreCompat; DISPLAY_W = 3120; DISPLAY_H = 1440; DISPLAY_FILE = DISPLAY_TMP; FIT = 'fit'; SMOOTH = true; SIZE = 100; RUBY_LIB = RUBY_LIB_TMP; end
load COMPAT
Dir.chdir(game)
def check(name, got, want) = (got == want ? puts("ok   #{name}") : (puts("FAIL #{name}: #{got.inspect} != #{want.inspect}"); $fail = true))
# Time units (Essentials v21 skips every character update when a frame takes "> 0.25" — i.e. always, in µs)
check "uptime in seconds", System.uptime, 5.0
$fake_us += 16_667
check "frame step below Essentials' 0.25 s limit", (System.uptime - 5.0) < 0.25, true
check "Graphics.delta unchanged before the game's version is known", Graphics.delta, 16_667
module Essentials; VERSION = "20.1"; end
check "Essentials v20: microseconds kept", Input.time?(2), 30_000
AceCoreCompat::Timing.reset!
module Essentials; MKXPZ_VERSION = "2.4.2/c9378cf"; end
check "Essentials for mkxp-z 2.4.2: Graphics.delta in seconds", Graphics.delta, 16_667 / 1_000_000.0
check "Essentials for mkxp-z 2.4.2: Input.time? in seconds", Input.time?(2), 0.03
check "Essentials for mkxp-z 2.4.2: System.delta in seconds", System.delta, $fake_us / 1_000_000.0
check "zlib", Zlib::Inflate.inflate(Zlib::Deflate.deflate("x")), "x"
# Discord Rich Presence: a missing `discord` is still an ordinary LoadError, without AceArcade's wrapper in its backtrace.
missing = begin; require "discord"; "loaded"; rescue LoadError => e; e; end
check "discord with no library still fails", missing.class, LoadError
check "wrapper kept out of the backtrace", missing.backtrace.none? { |l| l.start_with?("#{COMPAT}:") && l.include?("`require'") }, true
check "other failed requires unchanged", (begin; require "acecore_no_such_file"; 1; rescue LoadError => e; e.class; end), LoadError
check "no Discord invented", Object.const_defined?(:Discord), false
# The game's own library is there but is a PC binary that cannot be loaded (here: not a loadable library at all).
GEMS_TMP = Dir.mktmpdir; File.binwrite(File.join(GEMS_TMP, "discord.so"), "MZ not a library for this machine")
$LOAD_PATH.unshift(GEMS_TMP)
check "unloadable discord library: require succeeds", require("discord"), true
check "Discord is in the not-connected state", [Discord.connect(123), Discord.connect, Discord.connected?, Discord.update, Discord.disconnect,
  Discord.update_activity({ details: "Overworld" }), Discord.clear_activity, Discord.add_event_callback(:on_activity_join, proc {}),
  Discord.send_request_reply(1, Discord::ActivityJoinRequestReply::NO)], [false, false, false, nil, nil, false, false, false, false]
check "Discord says it is not available", Discord::ACEARCADE_NOT_AVAILABLE, true
check "Discord::User", Discord::User.new(1, "a", "0001", "x", false).username, "a"
check "second require like a loaded feature", require("discord"), false
check "methods the real extension lacks are not invented", (Discord.overlay rescue $!.class), NoMethodError
$LOAD_PATH.delete(GEMS_TMP)
# The engine's rbconfig folder goes last on the load path (a game's own files are found first), once.
check "rbconfig folder last on the load path", $LOAD_PATH.last, RUBY_LIB_TMP
check "display_width", Graphics.display_width, 3120
check "display_height", Graphics.display_height, 1440
check "file_exist? exact", System.file_exist?("Data/Scripts.rxdata"), true
check "file_exist? case", System.file_exist?("data\\SCRIPTS.rxdata"), true
check "file_exist? missing", System.file_exist?("Data/Nope.rxdata"), false
check "csv", System.parse_csv(%Q{a,"b,c",d\r\n1,"he said ""hi""","multi\nline"\n2\n}), [["a","b,c","d"],["1",'he said "hi"',"multi\nline"],["2","",""]]
check "is_bsd?", System.is_bsd?, false
check "bgm_volume default", Audio.bgm_volume, 100
Audio.bgm_set_volume(40, 1); check "bgm_set_volume", [Audio.bgm_volume(1), Audio.bgm_volume], [40, 100]
File.write(DISPLAY_TMP, '{"screenFit":"integer","screenSize":"80"}')
30.times { Graphics.update }
check "reports game resolution", File.read(File.join(File.dirname(DISPLAY_TMP), 'screen')), "512 384\n"
check "live fit: pixel-perfect, 80% area", [Graphics.fixed_aspect_ratio, Graphics.integer_scaling, Graphics.last_mile_scaling, Graphics.smooth_scaling, Graphics.acearcade_area], [true, true, false, false, 0.8]
check "engine update still runs", Graphics.updates, 30
sleep 1.1; File.write(DISPLAY_TMP, '{"screenFit":"fill","screenSize":"100"}')
30.times { Graphics.update }
check "live fit: stretch (sharp: integer step + smoothed last step), full area", [Graphics.fixed_aspect_ratio, Graphics.integer_scaling, Graphics.last_mile_scaling, Graphics.smooth_scaling, Graphics.acearcade_area], [false, true, true, true, 1.0]
Graphics.fixed_aspect_ratio = true # what the engine does after a window resize
30.times { Graphics.update }
check "stretch re-asserted after the engine re-locks the aspect ratio", Graphics.fixed_aspect_ratio, false
module Input
  UP = 8; DOWN = 2; LEFT = 4; RIGHT = 6; A = 11; B = 12; C = 13; X = 14; Y = 15; Z = 16; L = 17; R = 18
  @down = [UP, C]
  def self.press?(c) = @down.include?(c)
  def self.dir4 = 8
end
File.write(File.join(File.dirname(DISPLAY_TMP), 'input_test'), '')
6.times { Graphics.update }
check "controls test reports engine state", File.read(File.join(File.dirname(DISPLAY_TMP), 'input_state')), "UP C\ndir4=8\n"
class Scene_Intro; end
class Scene_Map; end
$game_map = Struct.new(:map_id).new(0)
check "load_data still returns the game's data", load_data("Data/PluginScripts.rxdata"), "data:Data/PluginScripts.rxdata"
$scene = Scene_Intro.new; Graphics.update
$scene = Scene_Map.new; $game_map.map_id = 12; 60.times { Graphics.update }
dd = File.dirname(DISPLAY_TMP)
tl = File.read(File.join(dd, 'timeline'))
check "timeline: engine ready, first data, plugins, first frame, scenes, first map",
  ["Engine ready", "first data file: Data/PluginScripts", "Loading plugins", "First frame drawn", "Scene: Scene_Intro", "Scene: Scene_Map", "First map shown (map 12)"].all? { |t| tl.include?(t) }, true
check "timeline uses one monotonic clock", tl.lines.map { |l| l.split("\t").first.to_i }.each_cons(2).all? { |a, b| b >= a }, true
check "scene log", File.read(File.join(dd, 'scenes')).include?("scene=Scene_Map map=12"), true
check "heartbeat", File.read(File.join(dd, 'heartbeat')).split[1, 2], ["Scene_Map", "12"]
# System.mount: Pokémon Flux mounts its archives at "." (the root)
System.mount("Data/Data_0.fpk", ".", false)
check "mount '.' mounts at the root", $mounts.last, ["Data/Data_0.fpk", nil, false]
System.mount("Data/b.fpk", ".\\Gfx\\")
check "mount point backslashes and ./ normalised", $mounts.last, ["Data/b.fpk", "Gfx", true]
System.mount("Data/c.fpk")
check "plain mount unchanged", $mounts.last, ["Data/c.fpk", nil, true]
# existing engine methods are not replaced
module Graphics; def self.display_width; 999; end; end
load COMPAT; check "keeps native", Graphics.display_width, 999
check "rbconfig folder added once", $LOAD_PATH.count(RUBY_LIB_TMP), 1
# After a second load of the compat file the require wrapper still works (no self-recursion) and Discord stays handled.
check "require after reload", (begin; require "acecore_no_such_file"; 1; rescue LoadError => e; e.class; end), LoadError
check "require of a real feature after reload", [require("set"), defined?(Set)].last, "constant"
check "discord stays handled after reload", ($LOAD_PATH.unshift(GEMS_TMP); r = require("discord"); $LOAD_PATH.delete(GEMS_TMP); r), false
exit($fail ? 1 : 0)
