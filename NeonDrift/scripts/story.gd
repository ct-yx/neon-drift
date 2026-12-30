extends RefCounted
## Route book for 追日. A station is always measured on one continuous ribbon.
const LENGTH := 10000.
const START := 3600.
const FIRST_CELLS := START+1100.
const FORK_REPAIR := 8610
const FIRST_CURRENT := 12000.
const CURRENT_PREVIEW := FIRST_CURRENT-480.
const COURT_PREVIEW := 7080.
const LIFT_PREVIEW := 13050.
const RIVER_PREVIEW := 35145.
const SKYWAY_PREVIEW := 38160.
# LENGTH is the address stride for the original scripted districts.
# Nine traffic sectors and the final set piece share one finish line.
const EXTRA := 25200.
const FINISH := LENGTH+EXTRA-150.
const FLYOVERS := [[9],[7,10,12],[11],[8,12]]
const COUNT := 5
const SEEDS := [16837,55147,87192,31961,92617]
const NAMES := ["黄昏网格","午夜通量","紫外禁区","雨城峡谷","蚀日"]
const TITLES := ["DUSK GRID","MIDNIGHT FLUX","ULTRAVIOLET","RAIN CANYON","ECLIPSE"]
const NUMBERS := ["第一章","第二章","第三章","第四章","第五章"]
# The grid and paint stay with a driver. Each city singles out one of them.
const DRIVERS := ["凌霄","紫电","赤隼","雨燕","白夜"]
const CHALLENGERS := [2,0,1,3]
const TACTICS := ["起步快，爱在直道上喷氮气","会抢右侧入口，走上层高架","弯道刹得晚，出弯就敢喷氮气","盯着绿箭头，靠加速带突围"]
const MUSIC := [&"drive",&"midnight",&"violet",&"rain",&"boss"]
const LINK_MUSIC := [&"coast",&"cloudline",&"mirror_error",&"before_sun"]
const CROSS_SECONDS := 3.
const RESULTS_AT := 2.25
const GRID_SECONDS := 1.2
const COUNT_SECONDS := 3
# Short pickups place the first full groove after the driver gets moving.
const IN_POINTS := [8.25,15.8,8.98,5.35,40.8]
const LINK_IN_POINTS := [7.,6.82,6.59,6.13]
enum { STANDARD, RUNWAY, CROSSING, CHICANE }

static func profile(section:int) -> int:
	match section:
		2,3,20,21,22,31,33,35: return RUNWAY
		12,14: return CROSSING
		30,32,34: return CHICANE
	return STANDARD
# Encounter score. H = hauler, R = ramp, P = patrol, B = barrier, W = wide barrier,
# L = laser. The second value is the lane, L uses sweep speed instead.
const BOOK := [
	[
		# Learn the fork on a clear road. The first jump has a straight
		# landing and a free middle lane for pilots who want to pass it.
		[11280,"R",3],[13280,"R",1],
		[14000,"H",3],[14575,"B",1],[15100,"P",4],[15720,"B",3],
		[16370,"P",0],[16765,"R",3],[17600,"W",0],[18140,"H",3],
		[18700,"P",4],[20370,"R",2],[21150,"P",0],[21800,"B",3],
		[22300,"W",0],[22900,"H",1],[23550,"P",4],[23965,"R",1],
		[25760,"B",1]],[
		[380,"P",0],[830,"H",3],[1650,"B",1],
		[2120,"R",1],[2500,"H",2],[2770,"H",3],[3140,"R",2],
		[3440,"P",4],[3900,"B",2],[4750,"P",0],
		[4890,"H",3],[5240,"W",0],[5880,"R",1],[6270,"H",2],[6560,"H",3],
		[6860,"B",2],[7130,"P",4],[7420,"H",1],[8370,"W",2],
		[8780,"H",2],[9180,"P",0],
		[10280,"H",1],[10880,"P",4],[11360,"R",3],[12100,"W",0],
		[12750,"H",3],[13320,"P",0],[14960,"R",2],[15710,"H",1],
		[16300,"H",3],[16760,"R",1],[17500,"P",4],[18120,"W",2],
		[18650,"H",1],[19380,"H",3],[19970,"P",0],[20360,"R",2],
		[22160,"R",3],[22900,"W",0],[23500,"H",3],[24000,"P",4],
		[24720,"H",1],[25340,"B",3],[25750,"R",2]],[
		[330,"R",2],[950,"L",7.5],[1690,"B",1],[2210,"L",8.0],
		[2810,"P",4],[3410,"L",8.7],[3900,"R",2],[4530,"L",9.0],
		[5090,"B",0],[5580,"L",7.4],[6070,"L",8.0],[6520,"L",8.6],
		[6940,"L",9.2],[7330,"L",9.8],[7690,"L",10.4],
		[8340,"P",0],[8830,"L",9.4],[9340,"H",2],
		[10330,"P",4],[10940,"B",1],[11460,"G",3],[12130,"H",3],
		[12790,"P",0],[13260,"G",1],[15050,"G",3],[15710,"B",3],
		[16330,"P",0],[16850,"G",1],[17570,"W",2],[18120,"H",1],
		[18570,"R",2],[19300,"P",4],[19950,"B",1],[20460,"G",3],
		[22260,"G",1],[22900,"H",3],[23540,"P",0],[24050,"G",3],
		[24700,"B",3],[25310,"P",4],[25755,"G",2]],[
		[350,"B",4],[850,"R",2],[1210,"P",0],[1560,"B",1],[1810,"R",1],
		[2140,"P",4],[2650,"W",1],[2990,"P",0],[3340,"H",2],
		[3860,"R",2],[4220,"P",0],[4560,"B",3],[4810,"R",3],
		[5140,"P",4],[5650,"H",2],[6010,"P",0],[6340,"B",3],
		[6860,"R",1],[7180,"P",3],[7590,"H",2],[7850,"P",4],
		[8110,"B",1],[8460,"H",2],[8980,"H",2],[9230,"P",0],
		[11360,"R",1],[12150,"P",4],[12790,"W",0],[13300,"H",3],
		[13910,"P",0],[14570,"B",3],[14960,"R",2],[15710,"H",1],
		[16350,"P",4],[16920,"W",0],[18560,"R",3],[19370,"P",0],
		[19940,"B",3],[20460,"P",4],[21140,"H",1],[21760,"W",2],
		[22160,"R",1],[22950,"P",4],[23560,"H",3],[24130,"B",1],
		[25760,"R",2]]
]
const BOOSTS := [[8350,8600,8830,15000,18600,22200,24000],
	[982,3260,3510,5990,6110,8140,9540,11400,13200,16800,20400,24000,25700],
	[1170,2920,4790,7990,9170,11300,13100,14900,18550,22100,25700],[2460,3930,5460,6930,7940,8505,9600,11400,13200,15100,16800,20400,22200,24000]]
# Keep green pads beyond the launch and its four airborne pickups.
const PAD_STARTS := [980.,1940.,2380.,3814.,4940.,5380.,6990.,7750.,8380.,9100.]
const PAD_LENGTH := 80.
const REPAIRS := [[FORK_REPAIR,10600,13800,17100,19500,22500,24200],[1820,4300,7080,8580,10580,13450,17070,19640,22460,24320],
	[1840,4230,5340,8020,9100,10630,13460,15990,18800,20650,23150,25000],[1120,2460,3500,4960,6670,8170,9040,11600,13460,15230,17030,18860,20620,22460,24250]]
const COLORS := [Color("ff8160"),Color("4feeff"),Color("db71ff"),Color("acf4ff"),Color("ff456f")]

# City-to-city races have their own ribbon, checkpoint and grid. F is a
# ramp convoy below a suspended fast lane. G is an offset clearance gate.
const LINKS := ["逐风外环","云端货港","棱镜回廊","破晓追逐"]
const LINK_CUES := [&"link_grid",&"link_flux",&"link_uv",&"link_rain"]
const LINK_BOOK := [
	[[580,"R",2],[1180,"P",0],[1570,"B",3],[2050,"R",1],[2610,"H",3],
	 [3080,"W",1],[3580,"P",4],[3950,"R",3],[4810,"B",2],[5210,"P",0],
	 [5730,"F",2],[6450,"H",3],[6990,"R",1],[7570,"P",0],[8130,"W",2],
	 [8660,"R",3],[9070,"P",4],[9370,"B",1],
		[10100,"P",4],[10630,"W",0],[11180,"H",3],[11780,"B",1],
		[12350,"R",2],[12820,"P",0],[13340,"B",3],[13920,"H",1],
		[14550,"P",4],[15180,"R",1],[15720,"W",2],[16500,"F",3],
		[17380,"H",1],[17900,"P",4],[18490,"B",1],[19000,"R",3],
		[19540,"P",0],[20120,"W",2],[20710,"H",1],[21230,"P",4],
		[21950,"B",3],[22510,"R",2],[23150,"P",0],[23740,"B",1],
		[24330,"H",3],[24800,"P",4],[25500,"R",2]],
	[[460,"F",3],[1240,"P",4],[1640,"H",1],[2040,"W",2],[2550,"R",1],
	 [3150,"B",0],[3650,"H",3],[4130,"F",1],[4890,"P",0],[5260,"W",1],
	 [5710,"F",3],[6500,"R",1],[7060,"P",4],[7510,"H",1],[8030,"R",2],
	 [8630,"B",3],[9130,"W",0],[9530,"R",2],
		[10070,"H",1],[10620,"P",4],[11250,"W",0],[11880,"H",3],
		[12340,"B",1],[12920,"F",1],[13840,"P",0],[14420,"H",3],
		[15050,"W",2],[15650,"R",1],[16250,"P",4],[16900,"H",1],
		[17560,"B",3],[18360,"F",3],[19280,"H",1],[19800,"P",0],
		[20300,"W",2],[20920,"H",3],[21320,"B",1],[21930,"F",1],
		[22870,"P",4],[23420,"H",3],[24040,"W",0],[24600,"P",0],
		[25430,"R",2]],
	[[530,"G",1],[1110,"G",3],[1540,"L",7.4],[2010,"R",3],[2680,"B",2],
	 [3180,"G",3],[3690,"G",1],[4130,"P",0],[4630,"L",8.2],[5200,"W",2],
	 [5730,"F",1],[6590,"G",3],[7070,"L",8.6],[7500,"G",1],[7980,"G",3],
	 [8420,"B",2],[8960,"R",1],[9520,"G",3],
		[10070,"P",4],[10680,"G",1],[11250,"B",3],[11860,"G",3],
		[12480,"P",0],[13010,"G",1],[13570,"G",3],[14150,"B",1],
		[14700,"R",2],[15300,"P",4],[15820,"G",3],[16390,"G",1],
		[16910,"W",2],[17560,"H",1],[18140,"P",0],[18670,"G",3],
		[19220,"B",1],[20160,"F",1],[21050,"G",3],[21650,"G",1],
		[22240,"P",4],[22840,"B",3],[23400,"G",1],[23970,"G",3],
		[24580,"P",0],[25470,"G",2]],
	[[480,"R",1],[1140,"R",3],[1660,"P",0],[2090,"G",3],[2490,"B",2],
	 [3010,"P",4],[3520,"R",2],[4110,"F",3],[4920,"P",0],[5310,"H",1],
	 [5780,"F",1],[6620,"G",1],[7050,"G",3],[7510,"W",1],[8020,"R",2],
	 [8510,"P",4],[8970,"R",1],[9470,"R",3],
		[10060,"R",3],[10670,"P",4],[11250,"B",1],[11840,"G",3],
		[12440,"H",1],[13060,"P",0],[13600,"R",2],[14180,"B",3],
		[14710,"F",1],[15610,"G",3],[16140,"P",4],[16740,"G",1],
		[17300,"H",3],[17840,"R",1],[18450,"B",1],[19000,"P",0],
		[19560,"W",2],[20160,"R",3],[20720,"P",4],[21310,"B",1],
		[21960,"F",3],[22870,"G",1],[23420,"G",3],[23930,"P",0],
		[24480,"R",2],[24980,"P",4],[25500,"R",2]]
]
const LINK_BOOSTS := [[880,1810,3220,3760,5410,7280,9260,10320,11910,13550,15490,17600,19330,20980,22800,24600,25240],
	[1430,2900,3820,5370,6810,7810,9290,10200,12110,13930,15810,17790,19500,21170,23100,24800,25230],[760,1810,2880,4380,5390,7770,8710,10370,12000,13730,15460,17170,18880,21330,23080,24850,25220],
	[840,1860,2720,3890,5480,7270,8770,9650,10300,12090,13780,15870,17550,19250,21020,23100,24760,25240]]
const LINK_REPAIRS := [[1440,3400,5130,6770,8490,10860,12600,14230,16000,18180,19900,21600,23400,25120],[1490,3210,5030,6830,8410,10780,12580,14330,16030,17820,19600,21450,23200,25000],
	[1340,2980,4430,5430,6840,8680,10850,12650,14420,16180,17900,19750,21690,23120,25100],[1390,2790,4730,5560,6870,8270,9180,10810,12630,14300,16230,18080,19860,21500,23170,25120]]
var link := false
var link_seconds := 0.
var link_points := 0
var active := false
var chapter := 0
var offset := 0.
var total := 0
var seconds := 0.
var rows: Array[Dictionary] = []
# The summary keeps one row per city. The radio counts every ranked finish,
# including the four intercity races, but never a retry or the boss.
var places: Array[int] = []
var stars:=0
var auto := false
var pending := {}
var cross_time := 0.
var entry_x := 0.
var entry_station := 0.
var entry_speed := 0.
var checkpoint := {}
var first := 0
var preview:=0.
var preview_link:=false

func begin(which: int, autoplay: bool, from_station:=0.) -> void:
	active = true
	preview=from_station
	preview_link=false
	auto = autoplay
	first = which
	rows.clear()
	places.clear()
	stars=0
	link_seconds = 0.
	link_points = 0
	total = 0
	seconds = 0.
	enter(which)

func enter(which: int, express:=false) -> void:
	link = express
	chapter = which
	offset = 0. if link else chapter*LENGTH
	cross_time = 0.
	checkpoint = {"score":total,"time":seconds,"shield":3,"charge":0.}

func music() -> StringName:
	return LINK_MUSIC[chapter] if link else MUSIC[chapter]

func mid_start() -> bool:
	return active and chapter==first and link==preview_link and preview>1.

func start_station() -> float:
	if mid_start(): return preview
	if link: return 0.
	return START if chapter==0 else offset

func travel(s:float) -> float:
	var previous:=chapter*2*FINISH+(FINISH if link else 0.)
	var leg:=s-offset
	if chapter<COUNT-1: leg=minf(leg,FINISH)
	return maxf(0.,previous+leg-START)

func progress(s: float) -> float:
	return clampf((s-start_station())/(offset+FINISH-start_station()),0.,1.)

func restore(arcade) -> void:
	total = checkpoint.score
	seconds = checkpoint.time
	arcade.reset()
	arcade.shields = checkpoint.shield
	arcade.energy = checkpoint.charge
	cross_time = 0.

# Save at race boundaries. No half-race rewards, collisions or moving objects
# are replayed when an unfinished stage is restarted.
func _snapshot(game,race:int) -> Dictionary:
	var results := rows.duplicate(true)
	for row in results:
		for driver in row.get("standings",[]):
			if driver.get("time",0.)==INF: driver.erase("time")
	return {"race":race,"first":first,"express":preview_link,"score":total,"time":seconds,
		"link_points":link_points,"link_seconds":link_seconds,"rows":results,"places":places.duplicate(),
		"stars":stars,"seed":game.events.seed_id,"trip":game.tower.trip.current.duplicate(true)}

func resume_or_save(game) -> void:
	if auto or preview!=0. or game.profile.session_only or not game.check_id.is_empty(): return
	var race := chapter*2+int(link)
	if game.profile.resume_race()!=race:
		game.profile.journey = _snapshot(game,race)
		game.profile.save()
		return
	var data:Dictionary = game.profile.journey
	first = int(data.first)
	preview_link = data.express
	total = int(data.score)
	seconds = data.time
	link_points = int(data.link_points)
	link_seconds = data.link_seconds
	stars = int(data.stars)
	rows.assign(data.rows.duplicate(true))
	for place in data.places: places.append(int(place))
	game.events.seed_id = int(data.seed)
	game.tower.trip.current = preload("res://scripts/last_trip.gd").read(data.trip)
	enter(chapter,link)

func finish(game) -> void:
	var a = game.arcade
	entry_x = game.pilot.lateral
	entry_speed = game.speed
	entry_station = game.distance
	var records:Array = game.profile.link_records if link else game.profile.records
	pending = {"chapter":chapter,"points":a.score,"time":game.elapsed,"near":a.near_misses,"cells":a.cells,
		"peak_kmh":roundi(a.peak_speed*3.6),"previous":records[chapter].duplicate()}
	if chapter<CHALLENGERS.size():
		pending.rank=game.traffic.rank
		places.append(pending.rank)
		pending.standings=game.traffic.standings(game.elapsed)
		if not link:
			var rival=game.traffic.rivals[CHALLENGERS[chapter]]
			pending.won=game.traffic.beaten(rival)
			pending.margin=game.traffic.margin(rival)
	if link:
		link_points += a.score
		link_seconds += game.elapsed
	else:
		rows.append(pending)
	total += a.score
	seconds += game.elapsed
	if not auto and not game.demo and preview==0.:
		if chapter==COUNT-1 and not game.demo and game.phase==game.Phase.ENDING:
			if not game.profile.settings.voice: game.profile.missed_dawn.remember(game.tower.heard)
			if first==0 and rows.size()==COUNT: game.profile.previous_run=game.tower.trip.finished()
		if not game.profile.session_only:
			game.profile.journey = {} if chapter==COUNT-1 else _snapshot(game,chapter*2+int(link)+1)
		game.profile.complete(chapter,a.score,game.elapsed,pending.peak_kmh,pending.get("rank",0),link)
	cross_time = 0.

static func race_time(t:float) -> String:
	var ms:=roundi(t*1000.)
	return "%02d:%02d.%03d"%[ms/60000,(ms/1000)%60,ms%1000]

static func timecode(t: float) -> String:
	var centis := roundi(t*100.)
	return "%02d:%02d.%02d"%[centis/6000,(centis/100)%60,centis%100]

static func zone(s: float) -> int:
	return clampi(floori(s/LENGTH),0,COUNT-1)

static func local(s: float) -> float:
	return maxf(0.,s-zone(s)*LENGTH)

static func feature(s: float) -> int:
	var x := local(s)
	match zone(s):
		0:
			if x>=7200.: return 0
		1:
			if (x>=1150. and x<3270.) or x>=4550.: return 2
		2:
			if x>=5200. and x<7950.: return 1
			if x>=7950.: return 0
		3,4: return 0
	var t := fposmod(x,1800.)
	return 1 if t>=950. and t<1150. else (2 if t>=1300. and t<1650. else 0)

static func blend(s: float, kind: int, width: float) -> float:
	var q := floorf(s/50.)*50.
	if feature(q)==kind:
		return minf(smoothstep(0.,width,s-q) if feature(q-50.)!=kind else 1.,
			smoothstep(0.,width,q+50.-s) if feature(q+50.)!=kind else 1.)
	return 0.

static func storm(s: float) -> float:
	return smoothstep(29820.,30130.,s)*(1.-smoothstep(39300.,39870.,s))

static func color(s: float) -> Vector3:
	var p := Vector3.RIGHT
	p = p.lerp(Vector3.UP,smoothstep(9780.,10065.,s))
	p = p.lerp(Vector3.BACK,smoothstep(19780.,20065.,s))
	p = p.lerp(Vector3(.06,.80,.14),smoothstep(29780.,30080.,s))
	return p.lerp(Vector3.RIGHT,smoothstep(39310.,39750.,s))

static func flat(s: float) -> bool:
	var x := local(s)
	match zone(s):
		0: return x>=7200.
		1: return x>=9000. or (x>=1800. and x<3600.) or (x>=4360. and x<7200.)
		2: return x>=5400.
		3: return x>=9000. or (x>=3000. and x<4500.)
		4: return true
	return x>=9000.
