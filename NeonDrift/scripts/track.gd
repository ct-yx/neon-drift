extends RefCounted

const Book = preload("res://scripts/story.gd")
const Dusk = preload("res://scripts/dusk_path.gd")
const Night = preload("res://scripts/night_route.gd")
const Skyway=preload("res://scripts/skyway.gd")
var skyway:Skyway
var story := false
var link := -1
# City scripts share a 10 km address space. The race continues past that
# district on its own road, without entering the next city's set pieces.
var city := -1
var outer_start := INF

func set_city(index:int) -> void:
	city=index
	outer_start=(city+1)*Book.LENGTH if city>=0 and city<4 else INF

func district(s:float) -> bool:
	return story and s<outer_start

func stage() -> int:
	if link>=0: return link*2+1
	return city*2 if city>=0 and city<4 else -1

func finale(s:float) -> float:
	if link>=0: return s-Night.START
	if city>=0 and city<4: return s-city*Book.LENGTH-Night.START
	return -INF

const BRIDGES := [14400.,18000.]
const RAMP_HALF := 3.5
const RAMP_LENGTH := 32.
const RAMP_HEIGHT := 2.8
const HALF_GAP := 17.

static func ramp_lane(hole:float) -> float:
	return 3.85 if hole==BRIDGES[0] else -3.85

static func ramp_height(d:float,reach:=80.) -> float:
	# d is measured from the lip. Match the launch slope at takeoff.
	if d<0.: return RAMP_HEIGHT*maxf(0.,1.+d/RAMP_LENGTH)
	return maxf(0.,RAMP_HEIGHT*(1.+d/RAMP_LENGTH+d/reach)*(1.-d/reach))

func bridge_at(s:float) -> float:
	if city==1:
		for hole:float in BRIDGES:
			if s>=hole-HALF_GAP and s<hole+HALF_GAP: return hole
	return INF

func open_gap(s:float) -> bool:
	if city==0 and Dusk.airborne(s): return true
	var u:=finale(s)
	return u>=0. and Night.arc(stage(),u).y>0.

func next_lip(s:float) -> float:
	if city==0 and s<Dusk.LIP: return Dusk.LIP-s
	var id:=stage()
	if id>=0 and id<Night.FLIGHTS.size():
		var u:=finale(s)
		for arc:Vector3 in Night.FLIGHTS[id]:
			if arc.x>u: return arc.x-u
	return INF

func scenery(s:float) -> float:
	# Do not activate the rain district by mileage during a link.
	if link>=0: return minf(s,29000.)
	if city<0 or city>=4: return s
	# Keep this city's sky and weather until the actual finish approach.
	return minf(s,maxf(outer_start-750.,s-Book.EXTRA))

# The three decks have one common longitudinal coordinate. A point on a
# moving leaf is published once for both the hull sweep and the mesh.
var fork:=-5000.
var merge:=-4000.
var express:=1.
var freight:=false
var atrium:=false
var sight:=-5000.
var sight_end:=-4000.
var delta:=0.
var joints:=PackedVector4Array()

# A travelling fracture front moves towards the driver. Only the distant
# portion can still drop. The final tangent is fixed before steering samples it.
func level(s:float,settled:=false) -> float:
	if delta==0. or s<=sight or s>=sight_end: return 0.
	var u:=(s-sight)/(sight_end-sight)
	var h:=delta*window(u,0.,.38,.61,1.)
	if delta>0. or settled or s-approach<=110.: return h
	var stagger:=16.*sin((s-sight)*TAU/50.)
	return h*(1.-smoothstep(110.,287.+stagger,s-approach))

func cascade(s:float) -> bool:
	return delta<0. and s>sight-820. and s<sight_end

func vista(s:float) -> bool:
	return s>sight-430. and s<sight_end+105.

func interchange(s:float) -> float:
	return window(s,fork-420.,fork-70.,merge,merge+206.)

func divided(s:float) -> bool:
	return s>=fork and s<merge

func moving(s:float) -> bool:
	return s>fork-850. and s<merge+280.

func sinking(s:float) -> float:
	if atrium: return 0.
	return -10.*window(s,fork,fork+148.,merge-135.,merge)

# Fold out successive leaves while their leading edge is still distant.
# No geometry can move under a pilot, even at full flow speed.
func joint(s:float,settled:=false) -> Vector4:
	if s<=fork or s>=merge: return Vector4.ZERO
	if atrium:
		var u:=(s-fork)/(merge-fork)
		var fly:=window(u,0.,.42,.58,1.)
		var wide:=fly*(.84+.16*cos(TAU*(u-.5)))
		var scale:=minf(1.,(merge-fork)/955.)
		return Vector4(-78.*wide,83.*fly,78.*wide,-58.*fly)*scale
	var lift:=window(s,fork,fork+193.,merge-182.,merge)
	var low:=window(s,fork+46.,fork+207.,merge-155.,merge)
	var h:=(53. if freight else 36.)*lift
	var rail:=21.*lift
	var b:=(-3. if freight else 14.)*low
	var v:=Vector4(-rail,h,14.*low,b) if express<0. else Vector4(-14.*low,b,rail,h)
	var d:=s-approach
	if d>130. and not settled:
		var u:=(s-fork)/50.
		var stagger:=28.*cos(u*PI)
		var a:=smoothstep(130.,318.+stagger,d)
		var c:=smoothstep(130.,325.-stagger,d)
		var travel:=(.63+.37*pow(sin(PI*u),2.))*lift
		# The low track folds down out of the skyline while the other
		# rises from below. A freight crossing keeps both crane paths clear.
		var low_start:=(-21. if freight else 48.)*travel
		var high_start:=-21.*travel
		v+=Vector4(11.*a*lift,a*((high_start-h) if express<0. else (low_start-b)),
			-11.*c*lift,c*((high_start-h) if express>0. else (low_start-b)))
	return v

func shift_at(s:float,arm:float,settled:=false) -> Vector2:
	if arm==0.: return Vector2(0.,sinking(s))
	var delta:=joint(s,settled)
	return Vector2(delta.x,delta.y) if arm<0. else Vector2(delta.z,delta.w)

func relative_joint(s:float) -> Vector4:
	var y:=sinking(s)
	return joint(s)-Vector4(0.,y,0.,y)
const SEGMENT := 50.0
const LANES := 5
const WIDTH := 4.2
const SHOULDER := WIDTH * .5
const HALF := LANES * WIDTH * 0.5 + SHOULDER
const LIMIT := HALF - 1.93
const HULL_MARGIN := HALF-LIMIT
# The plaza is one continuous surface until the three decks separate.
# Lateral coordinates stay in metres across the fan, including on the wings.
const FAN := 7300.
const SPLIT := 8100.
const JOIN := 9100.
const THROAT := 9450.
const WING := HALF*2.
const PLAZA := 56.
const CLIMB := 42.
const FLARE := .46
const HINGES:=13200.
const HINGE_END:=14250.
const LEAF:=150.
const LOCK_DISTANCE:=155.
const HILL:=35100.
const QUAY:=39600.

func riverside(s:float) -> bool:
	return district(s) and s>=HILL and s<QUAY

static func window(s:float, a:float, b:float, c:float, d:float) -> float:
	return smoothstep(a,b,s)*(1.-smoothstep(c,d,s))

func fan(s:float) -> float:
	return window(s,FAN,7700.,JOIN,THROAT) if story else 0.

func split(s:float) -> bool:
	return (story and s>=SPLIT and s<JOIN) or overhead(s) or divided(s)

func overhead(s:float) -> bool:
	return district(s) and skyway!=null and s>=Skyway.FORK and s<Skyway.JOIN

func harbour(s:float) -> float:
	if not district(s) or skyway==null: return 0.
	return window(s,Skyway.OPEN,Skyway.FORK,Skyway.JOIN,Skyway.CLOSE)

func metric(s:float,x:float) -> float:
	if delta!=0. and s>sight and s<sight_end:
		var dy:=(level(s+STEP,true)-level(s-STEP,true))/(2.*STEP)
		return sqrt(1.+dy*dy)
	if divided(s):
		var side:=branch(s,x)
		var slope:=(shift_at(s+STEP,side,true)-shift_at(s-STEP,side,true))/(2.*STEP)
		return sqrt(1.+slope.length_squared())
	if overhead(s) and absf(x)>HALF: return skyway.metric(s,signf(x))
	return 1.

func turn_at(s:float,x:float) -> float:
	if overhead(s) and absf(x)>HALF:
		var samples:=skyway.lane(signf(x)).turns
		var k:=Skyway.index(s)
		var i:=mini(floori(k),samples.size()-2)
		return lerpf(samples[i],samples[i+1],k-i)
	return curvature(s)

func branch(s:float,x:float) -> float:
	return signf(x) if split(s) and absf(x)>HALF else 0.

func half_width(s:float) -> float:
	var u:=finale(s)
	if u>=0.: return Night.width(stage(),u)
	if city==0:
		if s<Dusk.BANK:
			return HALF+4.*window(s,3500.,3580.,3730.,3920.)-2.35*window(s,4470.,4650.,4890.,5140.)
		if s>=10000.:
			return HALF-2.3*window(s,13800.,14000.,14400.,14600.)+5.*window(s,15600.,15800.,16070.,16400.) \
				-1.85*window(s,18000.,18200.,18600.,18800.)+3.*window(s,24450.,24700.,25150.,25500.)
	if atrium and s>=fork-420. and s<merge+206.:
		var flare:=32.*window(s,fork-400.,fork-235.,fork-195.,fork)
		if story: return HALF+WING*fan(s)+flare
		return HALF+WING*interchange(s)+flare
	if s>fork-420. and s<merge+206.: return HALF+WING*interchange(s)
	if not district(s): return HALF
	if s>=FAN and s<THROAT:
		return HALF+WING*window(s,FAN,7700.,JOIN,THROAT)+(PLAZA-3.*HALF)*window(s,FAN,7730.,7830.,SPLIT)
	if s>=5600. and s<7200.:
		return HALF+6.4*window(s,5600.,5830.,5920.,6240.)-2.2*window(s,6630.,6840.,6990.,7200.)
	if s>=13050. and s<14400.:
		return HALF+9.*window(s,13050.,13300.,13400.,13650.)-3.3*window(s,13650.,13800.,14000.,14290.)
	if s>=23550. and s<24450.:
		return HALF+8.4*window(s,23550.,23830.,24130.,24450.)
	if s>=36600. and s<37500.:
		return HALF-2.4*window(s,36600.,36850.,37200.,37500.)
	if s>=35100. and s<36600.:
		return HALF+5.4*window(s,35100.,35360.,35790.,36280.)
	if s>=Skyway.OPEN and s<Skyway.CLOSE:
		return HALF+WING*harbour(s)
	return HALF

# A divider grows from a painted seam. The legal interval moves continuously
# even if a high-speed jump straddles its tip or the player releases the stick.
func bounds(s:float,x:float) -> Vector2:
	var edge:=half_width(s)-HULL_MARGIN
	if not split(s): return Vector2(-edge,edge)
	var lip:=HULL_MARGIN*window(s,SPLIT,SPLIT+80.,JOIN-80.,JOIN)
	if divided(s): lip=HULL_MARGIN*window(s,fork,fork+40.,merge-40.,merge)
	if overhead(s): lip=HULL_MARGIN*window(s,Skyway.FORK,Skyway.FORK+38.,Skyway.JOIN-38.,Skyway.JOIN)
	if x>HALF: return Vector2(HALF+lip,edge)
	if x< -HALF: return Vector2(-edge,-HALF-lip)
	return Vector2(lip-HALF,HALF-lip)

static func lift_at(s:float) -> float:
	return CLIMB*window(s,SPLIT+65.,8510.,8680.,JOIN-65.)

func custom_span(s:float) -> bool:
	if finale(s)>=-150.: return true
	if Night.vista(stage(),finale(s)+Night.START)>0.:return true
	if city==0 and s<7300.: return true
	if vista(s): return true
	if s>=fork-450. and s<=merge+225.: return true
	return riverside(s) or (district(s) and ((s>=FAN and s<THROAT) or (s>=13050. and s<14300.)))

static func lane_x(index: int) -> float:
	return (index - (LANES - 1) * 0.5) * WIDTH

# Fixed ring shared by the swept hull, CPU attachments and the GPU road ribbon.
# Absolute integrals stay in doubles. Only differences enter Vector3.
const STEP := Skyway.STEP
const STRIDE := 20
const SIZE := 1120
const PERIOD := 1800.
const RENDER_SAMPLES := 481
const MAX_CURVATURE := .00385 # <= 24.71 degrees/s even at 112 m/s
const BEND_GAIN := [1.24,1.,1.,1.85,1.]
const MAX_PITCH := .115
const FIRST_CREST := 635.
const SIGHT_DISTANCE := 145.
const SECTOR := 1400.
const OPEN := 0
const TUNNEL := 1
const BRIDGE := 2

var seed_value := 0
var anchor := 0
var tail := 0
var rebases := 0
var anchor_x := 0.
var anchor_y := 0.
var sea_from := 0.
var sea_to := 0.
var sea_anchor := -100000
var anchor_z := 0.
var points_x := PackedFloat64Array()
var points_y := PackedFloat64Array()
var points_z := PackedFloat64Array()
var axes: Array[Basis] = []
var bends := PackedFloat32Array()
var unfolding:=false
var approach:=0.
var ribbon := PackedVector4Array()
var rng := RandomNumberGenerator.new()
var generated := -1
var sweep_a := 0.
var sweep_b := 0.
var sweep_c := 0.
var grade := 0.
var phase_shift := 0.

func _init() -> void:
	joints.resize(RENDER_SAMPLES)
	points_x.resize(SIZE)
	points_y.resize(SIZE)
	points_z.resize(SIZE)
	axes.resize(SIZE)
	bends.resize(SIZE)
	ribbon.resize(RENDER_SAMPLES*3)

func reset(key: int, start := 0.) -> void:
	seed_value = key
	approach=start
	unfolding=district(start) and start>HINGES-800. and start<HINGE_END-LOCK_DISTANCE
	anchor = (floori(start/SEGMENT)-1)*STRIDE
	tail = anchor
	rebases = 0
	generated = -1
	sea_anchor = -100000
	var first := posmod(anchor,SIZE)
	points_x[first] = 0.
	points_y[first] = 0.
	points_z[first] = SEGMENT
	axes[first] = Basis.IDENTITY
	bends[first] = 0.
	_fill()
	_publish()

func _chapter(id: int) -> void:
	generated = id
	var zone:=city if story and id>=50 else id/10
	rng.seed = (Book.SEEDS[zone] if story else seed_value) + 7919*id
	var direction := 1. if id == 0 or rng.randf() > .5 else -1.
	var difficulty := minf(1.,float(id)*.2)
	if story: difficulty = [.15,.55,.8,.65,0.][zone]
	sweep_a = direction*rng.randf_range(.30,.34)*(1.+difficulty*.22)
	sweep_b = -direction*rng.randf_range(.31,.36)*(1.+difficulty*.17)
	sweep_c = direction*rng.randf_range(.32,.405)*(1.+difficulty*.24)
	grade = rng.randf_range(.115,.143)
	phase_shift = rng.randi_range(-4,4)*STEP*2.

func _heading(t: float) -> float:
	if story and generated>=50:
		# Alternate long banked sweepers, climbing bends and quick reversals.
		match (generated+city)%4:
			0: return sweep_a*smoothstep(45.,330.,t)+(sweep_b-sweep_a)*smoothstep(380.,855.,t)-sweep_b*smoothstep(925.,1190.,t)
			1: return sweep_c*(smoothstep(60.,295.,t)-smoothstep(355.,580.,t))+sweep_b*(smoothstep(655.,900.,t)-smoothstep(950.,1190.,t))
			2: return sweep_a*smoothstep(65.,350.,t)+(sweep_b-sweep_a)*smoothstep(450.,820.,t)-sweep_b*smoothstep(940.,1210.,t)
			3: return sweep_c*(smoothstep(50.,425.,t)-smoothstep(670.,1120.,t))
	if link>=0:
		# Keep a tangent across the cantilever and leave room to land.
		if express_runway(generated):
			return sweep_c*(smoothstep(1040.,1340.,t)-smoothstep(1450.,1760.,t))
		match link:
			0: return sweep_a*smoothstep(80.,430.,t)+(sweep_b-sweep_a)*smoothstep(550.,1010.,t)-sweep_b*smoothstep(1270.,1710.,t)
			1: return sweep_b*(smoothstep(50.,305.,t)-smoothstep(410.,790.,t))+sweep_a*(smoothstep(1050.,1270.,t)-smoothstep(1430.,1750.,t))
			2: return sweep_a*(smoothstep(80.,330.,t)-smoothstep(495.,720.,t))-sweep_c*(smoothstep(1070.,1270.,t)-smoothstep(1480.,1750.,t))
	if story:
		if generated==2:
			# The grid starts here. Leave room to launch before the first
			# gentle turn, then unwind before the centre pickup line.
			return .45*(sweep_a*smoothstep(305.,590.,t)+(sweep_b-sweep_a)*smoothstep(690.,1040.,t) \
				- sweep_b*smoothstep(1350.,1690.,t))
		match Book.profile(generated):
			Book.RUNWAY:
				# Hold a tangent across each jump, including the landing at 950 km/h.
				var reverse:=795. if generated>=30 else 693.
				return sweep_a*smoothstep(40.,230.,t)+(sweep_b-sweep_a)*smoothstep(reverse,1020.,t) \
					- sweep_b*smoothstep(1420.,1720.,t)
			Book.CROSSING:
				return sweep_a*(smoothstep(90.,320.,t)-smoothstep(375.,602.,t)) \
					- sweep_c*(smoothstep(1135.,1390.,t)-smoothstep(1440.,1660.,t))
			Book.CHICANE:
				return sweep_a*smoothstep(85.+phase_shift,305.,t)+(sweep_b-sweep_a)*smoothstep(325.,655.,t) \
					- sweep_b*smoothstep(710.,940.,t)-sweep_c*.67*(smoothstep(1440.,1600.,t)-smoothstep(1630.,1790.,t))
	# Straight rests between cubic heading ramps. Alternating
	# directions cancel net heading, so the road cannot loop back on itself.
	return sweep_a*smoothstep(85.+phase_shift,305.,t) + (sweep_b-sweep_a)*smoothstep(325.,655.,t) \
		- sweep_b*smoothstep(710.,950.+phase_shift,t) - sweep_c*smoothstep(1175.,1425.,t) \
		+ sweep_c*smoothstep(1465.,1720.+phase_shift,t)

func express_runway(id:int) -> bool:
	return id in [3,14] or (link>=0 and id in Book.FLYOVERS[link]) or (link==1 and id==0) or (link in [1,3] and id==2)

func _slope(t: float, start: float, length: float) -> float:
	var u := clampf((t-start)/length,0.,1.)
	return sin(TAU*u)*sin(PI*u)

# The render ribbon only covers a few kilometres around the camera. An
# independent sampler can read the same bends anywhere without rebasing it.
func _section(station:float, loc:float) -> int:
	var id:=floori(loc/PERIOD)
	if station>=outer_start: id+=50
	elif story: id=40 if station>=40000. else id+Book.zone(station)*10
	if generated!=id: _chapter(id)
	return id

func _bend(t:float) -> float:
	return clampf((_heading(t+1.)-_heading(t-1.))*.5,-MAX_CURVATURE,MAX_CURVATURE)

func route_bend(station:float) -> float:
	var u:=finale(station)
	if u>=0.:
		var race:=stage()
		return Dusk.sample(Night.HEAD[race],Night.local(race,u)).y
	if city==0 and station>=Dusk.LIP: return Dusk.sample(Dusk.HEADINGS,station).y
	if station>=outer_start:
		var outer:=station-outer_start
		_section(station,outer)
		return _bend(fmod(outer,PERIOD))
	if story and Book.flat(station): return 0.
	if link<0 and not story and floori(station/PERIOD)%4==3 and fposmod(station,PERIOD)<1160.: return 0.
	var loc:=Book.local(station)*(1.2 if Book.zone(station)==3 else 1.) if story else station
	_section(station,loc)
	var gain:float=BEND_GAIN[Book.zone(station)] if story else 1.
	return _bend(fmod(loc,PERIOD))*gain

func _fill() -> void:
	while tail < anchor+SIZE-1:
		tail += 1
		var i := posmod(tail,SIZE)
		var prev := posmod(tail-1,SIZE)
		var station := maxf(0.,float(tail)*STEP)
		var original:=district(station)
		var scale := 1.2 if original and Book.zone(station)==3 else 1.
		var loc := Book.local(station)*scale if original else station
		if station>=outer_start: loc-=outer_start
		var id:=_section(station,loc)
		var t := fmod(loc,PERIOD)
		var bend:=_bend(t)
		var pitch := clampf(grade*_slope(t,400.,470.)+.064*_slope(t,1120.,640.),-MAX_PITCH,MAX_PITCH)
		var heading := _heading(t)
		if station>=outer_start:
			# A level landing and recovery straight at the end of each sector.
			pitch=grade*_slope(t,400.,470.)
		elif link>=0:
			if express_runway(id): pitch=.14*_slope(t,1080.,660.)
			elif link==2: pitch=.078*_slope(t,620.,630.)
			elif link==1: pitch=grade*1.35*_slope(t,235.,980.)
		elif not story and id>=3 and id%4==3 and t<1160.:
			heading=0.
			pitch=0.
			bend=0.
		if original:
			match Book.profile(id):
				Book.RUNWAY: pitch=grade*(_slope(t,800.,210.) if scale>1. else _slope(t,700.,310.))+.064*_slope(t,1430.,280.)
				Book.CROSSING: pitch=grade*_slope(t,190.,380.)+.064*_slope(t,1150.,490.)
				Book.CHICANE: pitch=grade*_slope(t,400.,470.)
			var gain:float=BEND_GAIN[Book.zone(station)]
			heading *= gain/scale
			bend *= gain
			if Book.flat(station):
				bend = 0.
				heading = 0.
				pitch = 0.
			# Pull up out of the lower viaduct, dive, then level off before the gap.
			if station>=13100. and station<14300.:
				pitch=.177*window(station,13100.,13290.,13570.,13700.)-.164*window(station,13700.,13850.,14100.,14300.)
			if riverside(station):
				# Ridge, upper streets, station and the final drop to the river.
				# Leave the launch, landing and boost intervals level.
				pitch=.158*window(station,35110.,35200.,35265.,35365.) \
					-.214*window(station,35680.,35910.,36290.,36470.) \
					-.134*window(station,36470.,36585.,36680.,36790.) \
					-.196*window(station,37220.,37380.,37570.,37730.) \
					+.106*window(station,38690.,38810.,38910.,39080.)
		if city==0:
			pitch=Dusk.pitch(station)
			if station>=Dusk.LIP:
				var turn:=Dusk.sample(Dusk.HEADINGS,station)
				heading=turn.x
				bend=turn.y
		var bank := -bend*47.
		if city==0 and station>9450.: bank=-bend*79.
		if original:
			bank += PI*.5*smoothstep(15500.,15850.,station)*(1.-smoothstep(16400.,16750.,station))
		var u:=finale(station)
		if u>=0.:
			var race:=stage()
			var direction:=Dusk.sample(Night.HEAD[race],Night.local(race,u))
			bend=direction.y
			axes[i]=Night.basis_at(race,u,direction)
		else: axes[i] = Basis.from_euler(Vector3(pitch,-heading,bank))
		bends[i] = bend
		var forward := -(axes[prev].z+axes[i].z).normalized()
		points_x[i] = points_x[prev]+forward.x*STEP
		points_y[i] = points_y[prev]+forward.y*STEP
		points_z[i] = points_z[prev]+forward.z*STEP

func _position(i: int) -> Vector3:
	return Vector3(points_x[i]-anchor_x,points_y[i]-anchor_y,points_z[i]-anchor_z)

# Reversible bridge hinges. Fold the whole cross section around one edge.
# A smooth envelope keeps adjacent leaves joined. The last 155 m are locked
# before the collision sweep and the minimum sight line can reach the leaf.
func _knot(k:int) -> Transform3D:
	var i:=posmod(k,SIZE)
	var pose:=Transform3D(axes[i],_position(i))
	var s:=k*STEP
	pose.origin.y+=level(s)
	if divided(s): pose.origin+=pose.basis.y*sinking(s)
	if unfolding and s>HINGES and s<HINGE_END:
		var leaf:=(s-HINGES)/LEAF
		var side:=1. if floori(leaf)%2==0 else -1.
		var envelope:=sin(PI*(leaf-floorf(leaf)))
		var angle:=side*1.24*envelope*envelope*smoothstep(LOCK_DISTANCE,355.,s-approach)
		var hinge:=side*half_width(s)
		var axis:=pose.basis.rotated(pose.basis.z,angle)
		pose.origin+=(axis.x-pose.basis.x)*hinge
		pose.basis=axis
	return pose

func _write_ribbon(first:int,last:int) -> void:
	for k in range(first,last):
		var i:=posmod(anchor+k,SIZE)
		var pose:=_knot(anchor+k)
		var p:=pose.origin
		var axis:=pose.basis
		var at:=(anchor+k)*STEP
		joints[k]=relative_joint(at)
		ribbon[k*3]=Vector4(p.x,p.y,p.z,bends[i]/MAX_CURVATURE)
		ribbon[k*3+1]=Vector4(axis.x.x,axis.x.y,axis.x.z,half_width(at))
		ribbon[k*3+2]=Vector4(axis.y.x,axis.y.y,axis.y.z,lift_at(at) if story and not atrium else 0.)

var static_ribbon := false

func _publish() -> void:
	var root := posmod(anchor,SIZE)
	anchor_x = points_x[root]
	anchor_y = points_y[root]
	anchor_z = points_z[root]
	# A normal 50 m advance retains 461 of 481 samples. Rebase positions
	# from track coordinates (no accumulated rounding), reuse the static axes.
	var first:=anchor*STEP
	var last:=first+(RENDER_SAMPLES-1)*STEP
	var stable:=not unfolding and not atrium and (last<fork-420. or first>merge+206.) and (delta==0. or last<sight or first>sight_end)
	var kept:=0
	if stable and static_ribbon and sea_anchor+STRIDE==anchor:
		kept=RENDER_SAMPLES-STRIDE
		for k in kept:
			var i:=(root+k)%SIZE
			var pos:=_position(i)
			var src:=(k+STRIDE)*3
			ribbon[k*3]=Vector4(pos.x,pos.y,pos.z,ribbon[src].w)
			ribbon[k*3+1]=ribbon[src+1]
			ribbon[k*3+2]=ribbon[src+2]
			joints[k]=Vector4.ZERO
	static_ribbon=stable
	_write_ribbon(kept,RENDER_SAMPLES)
	# Both ends of the height blend bound the entire 16-tile visible ribbon.
	# One extra tile on the far end makes this true across a 50 m rebase.
	var bound := INF
	for j in 17*STRIDE+1:
		var p := (root+j)%SIZE
		var at:=(anchor+j)*STEP
		var drop:=lift_at(at) if split(at) else 0.
		if divided(at): drop=49.
		if atrium and divided(at): drop=60.
		if delta<0.: drop-=level(at,true)
		bound = minf(bound,points_y[p]-drop-maxf(3.85,ribbon[j*3+1].w*absf(axes[p].x.y)+2.35))
	sea_from = sea_to if sea_anchor+STRIDE==anchor else bound
	sea_to = bound
	sea_anchor = anchor

func advance(station: float) -> bool:
	var next := (floori(station/SEGMENT)-1)*STRIDE
	var old:=approach
	var was_open:=unfolding
	approach=station
	unfolding=district(station) and station>HINGES-800. and station<HINGE_END-LOCK_DISTANCE
	if next == anchor:
		if was_open or unfolding: static_ribbon=false
		if cascade(station):
			_write_ribbon(maxi(0,floori((old+106.)/STEP)-anchor),mini(RENDER_SAMPLES,ceili((station+310.)/STEP)-anchor))
		if moving(station):
			for k in range(maxi(0,floori((old+125.)/STEP)-anchor),mini(RENDER_SAMPLES,ceili((station+363.)/STEP)-anchor)):
				joints[k]=relative_joint((anchor+k)*STEP)
		if was_open or unfolding:
			var stop:=ceili((station+355.)/STEP)-anchor+1 if was_open else RENDER_SAMPLES
			_write_ribbon(maxi(0,floori((old+LOCK_DISTANCE)/STEP)-anchor),stop)
		return false
	while anchor < next:
		anchor += STRIDE
		_fill()
		rebases += 1
	_publish()
	return true

func frame(station: float, offset := 0., route := 0., settled:=false) -> Transform3D:
	var u := station/STEP
	var lo := floori(u)
	assert(lo >= anchor and lo < tail)
	var i := posmod(lo,SIZE)
	var j := (i+1)%SIZE
	var a := u-lo
	var basis := axes[i].slerp(axes[j],a)
	var p:=_position(i).lerp(_position(j),a)
	if not settled and unfolding and station>=HINGES and station<=HINGE_END and station>approach+LOCK_DISTANCE-STEP:
		var lower:=_knot(lo)
		var upper:=_knot(lo+1)
		basis=lower.basis.slerp(upper.basis,a)
		p=lower.origin.lerp(upper.origin,a)
	if overhead(station):
		var arm:=route if route!=0. else branch(station,offset)
		if arm!=0.: return skyway.apply_route(Transform3D(basis,p),station,offset,arm,WING)
	p+=basis.x*offset
	if delta!=0. and station>=sight and station<=sight_end:
		p.y+=lerpf(level(lo*STEP,settled),level((lo+1)*STEP,settled),a)
		var incline:=(level(station+STEP,settled)-level(station-STEP,settled))/(2.*STEP)
		basis=basis.rotated(basis.x,atan(incline))
	if divided(station):
		var arm:=route if route!=0. else branch(station,offset)
		var lower:=shift_at(lo*STEP,arm,settled)
		var upper:=shift_at((lo+1)*STEP,arm,settled)
		var move:=lower.lerp(upper,a)
		p+=basis.x*move.x+basis.y*move.y
		var slope:=(shift_at(station+STEP,arm,settled)-shift_at(station-STEP,arm,settled))/(2.*STEP)
		return Transform3D(basis*Basis.from_euler(Vector3(atan(slope.y),-atan(slope.x),0.)),p)
	if split(station):
		var side:=route if route!=0. else branch(station,offset)
		if side!=0.:
			var h:=lerpf(lift_at(lo*STEP),lift_at((lo+1)*STEP),a)
			var slope:=(lift_at(station+STEP)-lift_at(station-STEP))/(2.*STEP)
			p+=side*h*(basis.x*FLARE-basis.y)
			basis=basis*Basis.from_euler(Vector3(-side*atan(slope),-side*atan(slope*FLARE),0.))
	return Transform3D(basis,p)

func curvature(station: float) -> float:
	var u := station/STEP
	var i := posmod(floori(u),SIZE)
	return lerpf(bends[i],bends[(i+1)%SIZE],u-floorf(u))

func sea_height(s: float, center_y: float) -> float:
	var u := (s-(anchor+STRIDE)*STEP)/SEGMENT
	return lerpf(sea_from,sea_to,clampf(u,0.,1.))-anchor_y-center_y

func ground_phase(center: Vector3) -> Vector2:
	return Vector2(fposmod(anchor_x+center.x,300.),fposmod(-anchor_z-center.z,300.))

static func feature(station: float) -> int:
	var t := fposmod(station,PERIOD)
	if t >= 950. and t < 1150.:
		return TUNNEL
	if t >= 1300. and t < 1650.:
		return BRIDGE
	return OPEN

static func tunnel_light(station: float) -> float:
	var t := fposmod(station,PERIOD)
	return smoothstep(922.,975.,t)*(1.-smoothstep(1117.,1171.,t))

static func abyss(station: float) -> float:
	var t := fposmod(station,PERIOD)
	return smoothstep(1180.,1330.,t)*(1.-smoothstep(1620.,1770.,t))

static func crest_distance(station: float) -> float:
	var t := fposmod(station,PERIOD)
	return t-FIRST_CREST if t < 1037.5 else t-1440.

static func palette(station: float) -> Vector3:
	var step := station/SECTOR
	var idx := floori(step)%3
	var colors := Vector3.ZERO
	colors[idx] = 1.-smoothstep(.765,1.,step-floorf(step))
	colors[(idx+1)%3] = 1.-colors[idx]
	return colors

func kind(s: float) -> int:
	if finale(s)>=0.: return OPEN
	if (link==2 or link==3 or (s>=outer_start and city in [2,3])) and Night.vista(stage(),finale(s)+Night.START)>0.:
		return OPEN
	if city==0: return Dusk.sector(s)
	if s>=outer_start:
		var x:=s-outer_start
		var part:=floori(x/PERIOD)
		if city==1 and part%3==1: return BRIDGE
		if city==2 and part%3==2 and fposmod(x,PERIOD)<1250.: return TUNNEL
		return feature(x)
	if link>=0:
		if express_runway(floori(s/PERIOD)): return BRIDGE
		if link==2 and fposmod(s,PERIOD)<1230.: return TUNNEL
		if link==1 and fposmod(s,PERIOD)>720.: return BRIDGE
	if vista(s): return OPEN
	if s>=fork-450. and s<merge+225.: return OPEN
	return Book.feature(s) if story else feature(s)

# The camera and tunnel mix must ease across the same 50 m span edges
# that the road renderer uses, including adjoining elevated sections.
func _link_blend(s:float,feature_id:int) -> float:
	var tile:=floorf(s/SEGMENT)*SEGMENT
	var t:=smoothstep(0.,SEGMENT,s-tile)
	var here:=kind(tile+SEGMENT*.5)==feature_id
	if not here: return 0.
	if kind(tile-SEGMENT*.5)!=feature_id: return t
	if kind(tile+SEGMENT*1.5)!=feature_id: return 1.-t
	return 1.

func light(s: float) -> float:
	if city==0 or link>=0 or s>=outer_start: return _link_blend(s,TUNNEL)
	if vista(s): return 0.
	if s>=fork-450. and s<merge+225.: return 0.
	return Book.blend(s,TUNNEL,48.) if story else tunnel_light(s)

func depth(s: float) -> float:
	if city==0 and s<7300.: return window(s,3420.,3600.,5660.,6980.)
	if link>=0 or s>=outer_start: return _link_blend(s,BRIDGE)
	return Book.blend(s,BRIDGE,50.) if story else abyss(s)

func colors(s: float) -> Vector3:
	if link>=0:
		var start:Vector3=[Vector3.RIGHT,Vector3.UP,Vector3.BACK,Vector3(.06,.8,.14)][link]
		var end:Vector3=[Vector3.UP,Vector3.BACK,Vector3(.06,.8,.14),Vector3.RIGHT][link]
		return start.lerp(end,smoothstep(600.,Book.FINISH-250.,s))
	return Book.color(scenery(s)) if story else palette(s)

func summit(s: float) -> float:
	if finale(s)>=0.: return 999.
	if city==0:
		for peak:float in [Dusk.CREST,10395.,16280.,19870.,23400.]:
			if absf(s-peak)<240.: return s-peak
		return 999.
	if link>=0 and express_runway(floori(s/PERIOD)): return fposmod(s,PERIOD)-1410.
	if s>=outer_start: return fposmod(s-outer_start,PERIOD)-FIRST_CREST
	if not story: return crest_distance(s)
	if s>=13100. and s<14220.: return s-13700.
	if riverside(s): return s-35795. if s<37000. else s-37305.
	if Book.flat(s): return 999.
	var scale := 1.2 if Book.zone(s)==3 else 1.
	var local:=Book.local(s)*scale
	var t:=fposmod(local,PERIOD)
	match Book.profile(Book.zone(s)*10+floori(local/PERIOD)):
		Book.RUNWAY: return (t-(905. if scale>1. else 855.) if t<1212.5 else t-1570.)/scale
		Book.CROSSING: return (t-380. if t<887.5 else t-1395.)/scale
		Book.CHICANE: return (t-635.)/scale
	return crest_distance(local)/scale

# Exclude the horizon around each summit, then check real sight rays from
# the outermost legal lanes against banked cross-sections and tunnel sides.
func visible_approach(station: float, offset: float) -> bool:
	var crest := summit(station)
	if crest > -90. and crest < 170.:
		return false
	# Schedule against the shape the pilot will drive, independent of
	# how far away the leaves were moving when the cue was first planned.
	var dest := frame(station,offset,0.,true)
	var aim := dest.origin+dest.basis.y*1.18
	var start := frame(station-SIGHT_DISTANCE,0.,0.,true)
	var shoulder:=HALF if split(station) else half_width(station-SIGHT_DISTANCE)
	for side in [-1.,1.]:
		var eye: Vector3 = start.origin+start.basis.y*3.08+start.basis.x*(side*(shoulder-HULL_MARGIN))
		for k in range(1,29):
			var probe := frame(station-SIGHT_DISTANCE+5.*k,0.,0.,true)
			var normal := probe.basis.z
			var t := normal.dot(probe.origin-eye)/normal.dot(aim-eye)
			var line := probe.inverse()*eye.lerp(aim,t)
			if line.y < .76 or absf(line.x)>half_width(station-SIGHT_DISTANCE+5.*k)-.25:
				return false
			if kind(station-SIGHT_DISTANCE+5.*k)==TUNNEL and line.y>7.3:
				return false
	return true
