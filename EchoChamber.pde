// ============================================================
//  ECHO CHAMBER 3D v5 — it is blind, it hunts by sound
//  WASD move · mouse look · SHIFT sprint · CTRL crouch · SPACE ping · ESC menu
// ============================================================

import javax.sound.sampled.*;
import java.nio.*;
import processing.opengl.*;
import com.jogamp.newt.opengl.GLWindow;

final int   MAZE_N       = 7;
final int   CELL         = 70;
final float WALL_H       = 70;
final float EYE_H        = 30;
final float PLAYER_R     = 8;
final float WALK_SPEED   = 2.2;    // silent
final float SPRINT_SPEED = 4.0;    // loud

final float ENEMY_WANDER = 0.8;
final float ENEMY_SEARCH = 1.7;
final float ENEMY_HUNT   = 2.6;    // faster than walking, slower than sprinting
final float SENSE_R      = CELL * 1.8;  // this close it finds you without sound
final float CROUCH_SPEED = WALK_SPEED * 0.45;
final float CROUCH_DROP  = 18;          // how far your eyes drop when you crouch
final int   EXPOSE_FRAMES = 180;        // 3 s crouched within its reach and it finds you anyway
final int   EXPOSE_DRAIN  = 600;        // ...and that 3 s budget takes 10 s to refill
final int   STONE_MAX    = 3;
final float STONE_NOISE  = CELL * 8;    // it hears a stone land this far away
final float STONE_SPEED  = 8;
final float STONE_G      = 0.35;
final int   FOOL_FRAMES  = 600;         // the same spot twice within 10 s and it doesn't fall for it
final float MENU_LOCK_R  = CELL * 7;    // this close the menu won't open (the red pulse starts at 4 cells)
final int   SPAM_FRAMES  = 90;          // a second refused press within this many frames gives you away
final float SPRINT_NOISE = CELL * 2.5;
final int   SHARDS       = 3;
final float FACE_Z       = 3.5;    // how far in front of the head centre the face hangs

final float SONAR_MAX    = 420;    // also how far away it hears the ping
final float SONAR_SPEED  = 10;
final int   SONAR_CD_FRM = 80;

final float WALL_FADE    = 0.985;
final float SR           = 44100;  // audio sample rate of data/sfx

int GW, GH;
byte[]  wallGrid;
float[] litGrid;

float px, pz, pyaw = 0, ppitch = 0;
float gx, gz, gLit = 0;
float ex, ez, eLit = 0;
float elx, elz;            // where the ping saw it — it keeps moving after
int   eState = 0;          // 0 wander · 1 searching a noise · 2 hunting you
float etx, etz;            // where it is heading
int   linger = 0;          // frames it stands still, listening
boolean enraged = false;
float stepAcc = 0;

ArrayList<PVector> enemyPath = new ArrayList<PVector>();
int pathTimer = 0;

ArrayList<float[]> shards = new ArrayList<float[]>();  // {x, z, lit}
int shardsNeeded = 0, collected = 0;

boolean sonarActive = false;
float sonarX, sonarZ;      // where you stood when you pinged: the wave spreads from there
float sonarR = 0;
int sonarCD = 0;

float stamina = 1;
boolean winded = false;
float heartTimer = 0, pulse = 0, fear = 0;
int dieT = 0;

PImage vignette;
PImage tWall, tFloor, tCeil, tTiles, tWood;   // data/tex: generated, made seamless by tools/textures
PImage face;               // data/face.png; falls back to a plain head if missing
float[] sPing, sHeart, sGrowl, sScreech, sShard, sUnlock, sHunt, sReveal, sPant, sCreak, sChain;
float[][] sStone = new float[3][];
float[][] sStep = new float[6][], sEStep = new float[6][];  // takes, so repeats don't sound copied
Clip bed, roomTone, breath;
int phantomT = 0;          // frames until the next false-alarm sound

// Creature: skeletal animation baked into per-frame vertex positions (tools/model/bake_creature.py)
float[] cUV, cPos, cHead;  // uv, positions [frame][vertex][xyz], head centre per frame
int cFrames, cVerts;
PImage cTex;
float cPhase = 0, elPhase = 0;   // animation frame now / when the ping saw it

// Camera bob: phase advances with distance walked, one footfall every PI
float bobPhase = 0, bobAmp = 0, roomVol = 0;
int lastStep = 0;

// Rooms carved out of the maze, as tile rectangles {x0, z0, x1, z1}
ArrayList<int[]> rooms = new ArrayList<int[]>();

boolean ctrlDown = false;  // held: ignore the keyboard's auto-repeat so a held Ctrl toggles once
boolean kW, kS, kA, kD, kShift;
final float MOUSE_SENS = 0.0028;   // radians per pixel of mouse movement
boolean mouseLook = false;          // cursor hidden and held in the window centre
boolean skipLook = true;            // first frame after grabbing the mouse: ignore the jump to the centre
int state = 0;             // 0 title · 1 play · 2 won · 3 lost · 4 being caught · 5 paused
int menuSel = 0;
int lastDeny = -9999;      // frame of the last refused menu press
float enemyBoost = 0;
int stones = 1;
ArrayList<float[]> thrown = new ArrayList<float[]>();   // {x, y, z, vx, vy, vz, hits}
float lureX = -9999, lureZ = -9999;
int lureF = -99999;
boolean crouch = false;
float crouchH = 0;         // 0 standing .. 1 crouched, eased
float exposure = 0;        // 0..1: how close it is to noticing you while you hide
boolean warned = false;    // it has stopped to listen this time      // +0.02 for every press of the menu spammed too close to it

// ------------------------------------------------------------
void setup() {
  size(1024, 768, P3D);
  surface.setResizable(true);   // drag or maximise it: the view and the UI follow
  loadSounds();
  vignette = makeVignette();
  face = loadImage("face.png");
  textureMode(NORMAL);
  textureWrap(REPEAT);
  tWall = loadImage("tex/wall.png");   tFloor = loadImage("tex/floor.png");
  tCeil = loadImage("tex/ceiling.png"); tTiles = loadImage("tex/tiles.png");
  tWood = loadImage("tex/wood.png");
  loadFonts();
  ((PGraphicsOpenGL) g).textureSampling(2);  // nearest: crisp PSX texels
  loadCreature();
  generateMaze();
  reset();
}

void generateMaze() {
  GW = 2 * MAZE_N + 1;
  GH = 2 * MAZE_N + 1;
  wallGrid = new byte[GW * GH];
  litGrid  = new float[GW * GH];
  java.util.Arrays.fill(wallGrid, (byte)1);

  ArrayList<int[]> stack = new ArrayList<>();
  wallGrid[1 * GW + 1] = 0;
  stack.add(new int[]{1, 1});

  int[] dx = {0, 0, 1, -1};
  int[] dz = {-1, 1, 0, 0};

  while (!stack.isEmpty()) {
    int[] cur = stack.get(stack.size() - 1);
    int cx = cur[0], cz = cur[1];

    ArrayList<Integer> dirs = new ArrayList<>();
    for (int i = 0; i < 4; i++) {
      int nx = cx + dx[i] * 2;
      int nz = cz + dz[i] * 2;
      if (nx > 0 && nx < GW - 1 && nz > 0 && nz < GH - 1
          && wallGrid[nz * GW + nx] == 1) {
        dirs.add(i);
      }
    }

    if (dirs.isEmpty()) {
      stack.remove(stack.size() - 1);
    } else {
      int dir = dirs.get(int(random(dirs.size())));
      int nx = cx + dx[dir] * 2;
      int nz = cz + dz[dir] * 2;
      int wx = cx + dx[dir];
      int wz = cz + dz[dir];
      wallGrid[wz * GW + wx] = 0;
      wallGrid[nz * GW + nx] = 0;
      stack.add(new int[]{nx, nz});
    }
  }
  carveRooms();
  placeProps();
}

// Knocks out the walls inside a few 2x2 or 3x3-cell blocks. The maze stays connected (it only gains loops),
// and the big ones keep a pillar in the middle to circle around.
void carveRooms() {
  rooms.clear();
  for (int tries = 0; tries < 80 && rooms.size() < 3; tries++) {
    int w = 2 + int(random(2)), h = 2 + int(random(2));  // cells
    int cx = int(random(MAZE_N - w + 1)), cz = int(random(MAZE_N - h + 1));
    if (cx == 0 && cz == 0) continue;                           // start cell
    if (cx + w == MAZE_N && cz + h == MAZE_N) continue;         // exit cell
    int x0 = 2 * cx + 1, z0 = 2 * cz + 1, x1 = 2 * (cx + w) - 1, z1 = 2 * (cz + h) - 1;
    boolean clash = false;
    for (int[] r : rooms) if (x0 <= r[2] + 3 && x1 >= r[0] - 3 && z0 <= r[3] + 3 && z1 >= r[1] - 3) clash = true;
    if (clash) continue;
    for (int z = z0; z <= z1; z++) for (int x = x0; x <= x1; x++) wallGrid[z * GW + x] = 0;
    int spawn = MAZE_N | 1;                                     // where the creature starts
    int px_ = 2 * cx + w, pz_ = 2 * cz + h;
    if (!(px_ == spawn && pz_ == spawn)) wallGrid[pz_ * GW + px_] = 1;
    rooms.add(new int[]{x0, z0, x1, z1});
  }
}

boolean inRoom(float x, float z) {
  int tx = int(x / CELL), tz = int(z / CELL);
  for (int[] r : rooms) if (tx >= r[0] && tx <= r[2] && tz >= r[1] && tz <= r[3]) return true;
  return false;
}

void reset() {
  px = 1.5 * CELL;
  pz = 1.5 * CELL;

  if      (!isWall(px + CELL * 0.7, pz)) pyaw = HALF_PI;
  else if (!isWall(px, pz + CELL * 0.7)) pyaw = PI;
  else if (!isWall(px - CELL * 0.7, pz)) pyaw = -HALF_PI;
  else if (!isWall(px, pz - CELL * 0.7)) pyaw = 0;
  else pyaw = HALF_PI;
  ppitch = 0;

  gx = (GW - 1.5) * CELL;
  gz = (GH - 1.5) * CELL;
  gLit = 0;

  // Spawns in the middle of the maze, out of reach of your first ping
  int mid = MAZE_N | 1;
  ex = (mid + 0.5) * CELL;
  ez = (mid + 0.5) * CELL;
  eLit = 0;
  eState = 0;
  linger = 0;
  enraged = false;
  stepAcc = 0;
  cPhase = 0;
  elPhase = 0;
  enemyPath.clear();
  pickWanderTarget();

  placeShards();
  shardsNeeded = shards.size();
  collected = 0;

  sonarActive = false;
  sonarR = 0;
  sonarCD = 0;

  stamina = 1;
  winded = false;
  bobPhase = 0;
  bobAmp = 0;
  lastStep = 0;
  heartTimer = 0;
  pulse = 0;
  fear = 0;
  dieT = 0;
  phantomT = 900;
  playFrames = 0;
  pings = 0;
  walked = 0;
  toastT = 0;
  menuSel = 0;
  lastDeny = -9999;
  enemyBoost = 0;
  stones = 1;
  thrown.clear();
  lureF = -99999;
  crouch = false;
  crouchH = 0;
  exposure = 0;
  warned = false;

  kW = kS = kA = kD = kShift = false;

  java.util.Arrays.fill(litGrid, 0);
  state = 0;
}

// Shards sit in dead ends: you have to walk in, and then back out past it
void placeShards() {
  shards.clear();
  ArrayList<int[]> ends = new ArrayList<int[]>();
  for (int z = 1; z < GH; z += 2) {
    for (int x = 1; x < GW; x += 2) {
      if (x + z < 6) continue;                  // not right beside the start
      if (x == GW - 2 && z == GH - 2) continue; // not on the exit
      int walls = wallGrid[z * GW + x - 1] + wallGrid[z * GW + x + 1]
                + wallGrid[(z - 1) * GW + x] + wallGrid[(z + 1) * GW + x];
      if (walls == 3) ends.add(new int[]{x, z});
    }
  }
  java.util.Collections.shuffle(ends);
  // One shard sits in a corner of a room: open ground, nowhere to hide
  ArrayList<int[]> corners = new ArrayList<int[]>();
  for (int[] r : rooms) for (int k = 0; k < 4; k++) {
    int x = (k % 2 == 0) ? r[0] : r[2], z = (k < 2) ? r[1] : r[3];
    if (x + z >= 6 && !(x == GW - 2 && z == GH - 2)) corners.add(new int[]{x, z});
  }
  int fromEnds = SHARDS;
  if (!corners.isEmpty()) {
    int[] c = corners.get(int(random(corners.size())));
    shards.add(new float[]{(c[0] + 0.5) * CELL, (c[1] + 0.5) * CELL, 0});
    fromEnds--;
  }
  for (int i = 0; i < min(fromEnds, ends.size()); i++) {
    shards.add(new float[]{(ends.get(i)[0] + 0.5) * CELL, (ends.get(i)[1] + 0.5) * CELL, 0});
  }
}

boolean isWall(float x, float z) {
  int gxi = int(x / CELL);
  int gzi = int(z / CELL);
  if (gxi < 0 || gxi >= GW || gzi < 0 || gzi >= GH) return true;
  return wallGrid[gzi * GW + gxi] == 1;
}

boolean hitsWall(float x, float z, float r) {
  return isWall(x - r, z - r) || isWall(x + r, z - r) ||
         isWall(x - r, z + r) || isWall(x + r, z + r);
}

float d3(float x1, float y1, float z1, float x2, float y2, float z2) {
  float dx = x1 - x2, dy = y1 - y2, dz = z1 - z2;
  return sqrt(dx*dx + dy*dy + dz*dz);
}

// ------------------------------------------------------------
//  BFS pathfinding from the enemy to any point
// ------------------------------------------------------------
ArrayList<PVector> pathTo(float tx, float tz) {
  ArrayList<PVector> path = new ArrayList<PVector>();
  int ex0 = int(ex / CELL), ez0 = int(ez / CELL);
  int tx0 = int(tx / CELL), tz0 = int(tz / CELL);
  if (ex0 < 0 || ex0 >= GW || ez0 < 0 || ez0 >= GH) return path;
  if (tx0 < 0 || tx0 >= GW || tz0 < 0 || tz0 >= GH) return path;
  if (wallGrid[ez0 * GW + ex0] == 1) return path;  // enemy inside wall

  int[] parent = new int[GW * GH];
  boolean[] visited = new boolean[GW * GH];
  java.util.Arrays.fill(parent, -1);

  int[] queue = new int[GW * GH];
  int qh = 0, qt = 0;
  int startIdx = ez0 * GW + ex0;
  int targetIdx = tz0 * GW + tx0;
  queue[qt++] = startIdx;
  visited[startIdx] = true;

  int[] dxs = {0, 0, 1, -1};
  int[] dzs = {-1, 1, 0, 0};

  while (qh < qt) {
    int cur = queue[qh++];
    if (cur == targetIdx) break;
    int cxi = cur % GW, czi = cur / GW;
    for (int i = 0; i < 4; i++) {
      int nxi = cxi + dxs[i], nzi = czi + dzs[i];
      if (nxi < 0 || nxi >= GW || nzi < 0 || nzi >= GH) continue;
      int nidx = nzi * GW + nxi;
      if (visited[nidx] || wallGrid[nidx] == 1) continue;
      visited[nidx] = true;
      parent[nidx] = cur;
      queue[qt++] = nidx;
    }
  }

  if (visited[targetIdx]) {
    int cur = targetIdx;
    while (cur != startIdx && cur != -1) {
      path.add(0, new PVector((cur % GW) * CELL + CELL * 0.5, (cur / GW) * CELL + CELL * 0.5));
      cur = parent[cur];
    }
  }
  return path;
}

// Wanders, but drifts your way: best of 3 random cells by distance to you
void pickWanderTarget() {
  float best = Float.MAX_VALUE;
  for (int i = 0; i < 6; i++) {
    float cx = (int(random(MAZE_N)) * 2 + 1.5) * CELL;
    float cz = (int(random(MAZE_N)) * 2 + 1.5) * CELL;
    if (isWall(cx, cz)) continue;
    float d = dist(cx, cz, px, pz);
    if (d < best) { best = d; etx = cx; etz = cz; }
  }
  pathTimer = 0;
}

// Any noise within range pulls it to where the noise was made
void hearNoise(float x, float z, float range) {
  if (state != 1 || dist(x, z, ex, ez) > range) return;
  if (eState == 0) {
    playAt(sGrowl, ex, ez, CELL * 14, 0.8);  // you hear it notice
    if (toastT <= 0) toast("IT HEARD THAT");
  }
  if (eState < 2) eState = 1;
  etx = x;
  etz = z;
  linger = 0;
  pathTimer = 0;
}

// ------------------------------------------------------------
void draw() {
  background(0);
  mouseTurn();
  if (state == 1 || state == 4) update();

  render3D();
  drawHUD2D();

  if (state == 0) drawTitleScreen();
  else if (state == 5) drawPauseMenu();
  else if (state == 2) drawEndScreen(true);
  else if (state == 3) drawEndScreen(false);
}

void update() {
  if (state == 4) { updateDeath(); return; }
  playFrames++;

  movePlayer();
  updateSonar();
  updateEnemy();
  updateShards();
  updateStones();

  if (gLit > 0) { gLit *= WALL_FADE; if (gLit < 0.005) gLit = 0; }
  if (eLit > 0) { eLit *= WALL_FADE; if (eLit < 0.005) eLit = 0; }

  // Heartbeat: your only gauge of how close it is
  fear = constrain(map(dist(px, pz, ex, ez), CELL * 4, CELL, 0, 1), 0, 1);
  pulse *= 0.9;
  if (--heartTimer <= 0) {
    heartTimer = lerp(70, 18, fear);
    play(sHeart, 0.3 + 1.2 * fear, 0);
    pulse = fear;
  }

  // Room tone swells in when you walk into a room; its breath comes up as it nears
  roomVol = lerp(roomVol, inRoom(px, pz) ? 1 : 0, 0.03);
  setClip(roomTone, roomVol, 0);
  setClip(breath, 0.9 * sq(max(0, 1 - dist(px, pz, ex, ez) / (CELL * 4))), panTo(ex, ez));

  // False alarms: a creak or a chain somewhere near you, every 25-50 s
  if (--phantomT <= 0) {
    phantomT = int(random(1500, 3000));
    float a = random(TWO_PI), r = random(CELL * 3, CELL * 6);
    playAt(random(1) < 0.5 ? sCreak : sChain, px + cos(a) * r, pz + sin(a) * r, CELL * 12, 0.7);
  }

  if (collected == shardsNeeded && dist(px, pz, gx, gz) < 30) state = 2;
  if (dist(px, pz, ex, ez) < 22) {
    state = 4;
    dieT = 0;
    crouch = false;
    crouchH = 0;
    play(sScreech, 1, 0);
    play(sReveal, 0.6, 0);
  }
}

void movePlayer() {
  float fwdX = sin(pyaw), fwdZ = -cos(pyaw);
  float rgtX = cos(pyaw), rgtZ = sin(pyaw);

  boolean moving = kW || kS || kA || kD;
  if (stamina <= 0 && !winded) { winded = true; play(sPant, 0.6, 0); }
  if (winded && stamina > 0.35) winded = false;  // can't tap-sprint on empty
  boolean sprint = kShift && moving && !winded && !crouch;
  stamina = constrain(stamina + (sprint ? -1 / 150.0 : 1 / 360.0), 0, 1);
  float spd = sprint ? SPRINT_SPEED : crouch ? CROUCH_SPEED : WALK_SPEED;
  crouchH = lerp(crouchH, crouch ? 1 : 0, 0.15);

  float mx = 0, mz = 0;
  if (kW) { mx += fwdX; mz += fwdZ; }
  if (kS) { mx -= fwdX; mz -= fwdZ; }
  if (kD) { mx += rgtX; mz += rgtZ; }
  if (kA) { mx -= rgtX; mz -= rgtZ; }
  if ((kW || kS) && (kA || kD)) { mx *= 0.707; mz *= 0.707; }
  mx *= spd;
  mz *= spd;

  float ox = px, oz = pz;
  if (!hitsWall(px + mx, pz, PLAYER_R)) px += mx;
  if (!hitsWall(px, pz + mz, PLAYER_R)) pz += mz;

  // One footfall every PI of phase: tied to distance actually walked, so a wall stops the steps too
  float moved = dist(ox, oz, px, pz);
  walked += moved;
  bobPhase += moved * 0.04;
  bobAmp = lerp(bobAmp, moved > 0.1 ? (sprint ? 1 : crouch ? 0.3 : 0.55) : 0, 0.12);
  int stepNo = int(bobPhase / PI);
  if (stepNo != lastStep) {
    lastStep = stepNo;
    play(anyTake(sStep), sprint ? 0.6 : crouch ? 0.05 : 0.2, 0);
    if (sprint) hearNoise(px, pz, SPRINT_NOISE);
  }

  ppitch = constrain(ppitch, -PI / 3.0, PI / 3.0);
}

void updateSonar() {
  if (sonarActive) {
    sonarR += SONAR_SPEED;
    if (sonarR > SONAR_MAX) {
      sonarActive = false;
      sonarCD = SONAR_CD_FRM;
    }
  } else if (sonarCD > 0) {
    sonarCD--;
  }

  for (int i = 0; i < litGrid.length; i++) {
    if (litGrid[i] > 0) {
      litGrid[i] *= WALL_FADE;
      if (litGrid[i] < 0.005) litGrid[i] = 0;
    }
  }

  if (!sonarActive) return;
  float r0 = max(0, sonarR - 20);
  float r1 = sonarR + 20;
  for (int gzi = 0; gzi < GH; gzi++) {
    for (int gxi = 0; gxi < GW; gxi++) {
      int idx = gzi * GW + gxi;
      float d = d3(sonarX, EYE_H, sonarZ, gxi * CELL + CELL * 0.5, WALL_H * 0.5, gzi * CELL + CELL * 0.5);
      if (d > r0 && d < r1) litGrid[idx] = 1.0;
    }
  }

  float dg = d3(sonarX, EYE_H, sonarZ, gx, EYE_H, gz);
  if (dg > r0 && dg < r1) gLit = 1.0;

  // Freeze a snapshot of where it stood: the echo is already out of date
  float de = d3(sonarX, EYE_H, sonarZ, ex, EYE_H, ez);
  if (de > r0 && de < r1) {
    if (eLit < 0.5) playAt(sReveal, ex, ez, Float.MAX_VALUE, 0.5);  // once per ping that finds it
    eLit = 1.0; elx = ex; elz = ez; elPhase = cPhase;
  }

  for (float[] s : shards) {
    float ds = d3(sonarX, EYE_H, sonarZ, s[0], EYE_H, s[1]);
    if (ds > r0 && ds < r1) s[2] = 1.0;
  }
}

void updateEnemy() {
  float pd = dist(px, pz, ex, ez);
  // Crouched, it can't feel you nearby, but only for so long: the time adds up, and drains back slowly
  boolean hidden = crouch && eState != 2 && exposure < 1;
  if (pd < SENSE_R && hidden) {
    exposure += 1.0 / EXPOSE_FRAMES;
    if (exposure > 0.5 && !warned) { warned = true; linger = 50; }   // it stops dead and listens
  } else if (pd >= SENSE_R) {
    exposure = max(0, exposure - 1.0 / EXPOSE_DRAIN);
    if (exposure < 0.2) warned = false;
  }
  if (pd < SENSE_R && !hidden) {
    if (eState != 2) playAt(sHunt, ex, ez, CELL * 6, 0.8);  // swell as it closes in
    eState = 2; etx = px; etz = pz; linger = 0;
  }
  else if (eState == 2) eState = 1;  // lost you: searches where it last felt you

  if (linger > 0) { linger--; return; }  // silence: it is listening

  if (--pathTimer <= 0 || enemyPath.isEmpty()) {
    pathTimer = 15;
    enemyPath = pathTo(etx, etz);
  }

  float spd = (eState == 2 ? ENEMY_HUNT : eState == 1 ? ENEMY_SEARCH : ENEMY_WANDER)
            * (enraged ? 1.25 : 1) * (1 + enemyBoost);
  boolean toGoal = enemyPath.isEmpty();
  float tx = toGoal ? etx : enemyPath.get(0).x;
  float tz = toGoal ? etz : enemyPath.get(0).y;
  float dx = tx - ex, dz = tz - ez;
  float dd = sqrt(dx*dx + dz*dz);
  if (dd > spd) {
    ex += dx / dd * spd;
    ez += dz / dd * spd;
    cPhase += spd * 0.9;
  } else {
    ex = tx;
    ez = tz;
    if (!toGoal) enemyPath.remove(0);
    else if (eState != 2) {           // reached the noise, nothing there
      if (eState == 1) linger = 100;
      eState = 0;
      pickWanderTarget();
    }
  }

  // Footsteps, panned to where it really is
  stepAcc += spd;
  if (stepAcc > 38) {
    stepAcc = 0;
    playAt(anyTake(sEStep), ex, ez, CELL * 6, 1.2);
  }
}

void updateShards() {
  for (int i = shards.size() - 1; i >= 0; i--) {
    float[] s = shards.get(i);
    if (s[2] > 0) s[2] *= WALL_FADE;
    if (dist(px, pz, s[0], s[1]) > 25) continue;

    shards.remove(i);
    collected++;
    play(sShard, 0.8, 0);
    toast(collected == shardsNeeded ? "THE HATCH IS OPEN. IT HEARD THAT." : "SHARD " + collected + " OF " + shardsNeeded);
    if (collected == shardsNeeded) {
      // The exit opens with a sound from its direction, and it hears that too
      enraged = true;
      hearNoise(px, pz, Float.MAX_VALUE);
      playAt(sUnlock, gx, gz, Float.MAX_VALUE, 0.9);
    } else {
      hearNoise(px, pz, CELL * 4);
    }
  }
}

void updateDeath() {
  dieT++;
  // Snap the view onto it and look up at its face as it closes in
  float ty = atan2(ex - px, -(ez - pz));
  pyaw += atan2(sin(ty - pyaw), cos(ty - pyaw)) * 0.3;
  float d = max(dist(px, pz, ex, ez), 0.01);
  float nd = lerp(d, 20, 0.3);  // settle at face distance, however close it caught you
  ex = px + (ex - px) / d * nd;
  ez = pz + (ez - pz) / d * nd;
  float headY = cFrames > 0 ? cHead[3 * (int(cPhase) % cFrames) + 1] : -50;
  ppitch = lerp(ppitch, -atan2(EYE_H - (WALL_H + headY), nd), 0.2);  // look up at its head
  pulse = 1;
  if (dieT > 75) state = 3;
}

// ------------------------------------------------------------
void loadCreature() {
  byte[] raw = loadBytes("creature/creature.mesh");
  cTex = loadImage("creature/creature.png");
  if (raw == null || cTex == null) { println("missing creature model: data/creature"); cFrames = 0; return; }
  ByteBuffer bb = ByteBuffer.wrap(raw).order(ByteOrder.LITTLE_ENDIAN);
  cFrames = bb.getInt();
  cVerts = bb.getInt();
  FloatBuffer fb = bb.asFloatBuffer();
  cUV = new float[cVerts * 2];
  cPos = new float[cFrames * cVerts * 3];
  fb.get(cUV);
  fb.get(cPos);
  // Head centre per frame: the vertices that make up the head at rest (frame 0), followed through the animation,
  // so a raised arm or a bent head can't drag the face off it
  float top = 0;
  for (int v = 0; v < cVerts; v++) top = min(top, cPos[3 * v + 1]);
  IntList head = new IntList();
  for (int v = 0; v < cVerts; v++) if (cPos[3 * v + 1] < top + 7) head.append(v);
  cHead = new float[cFrames * 3];
  for (int f = 0; f < cFrames; f++) {
    for (int v : head) for (int k = 0; k < 3; k++) cHead[3 * f + k] += cPos[f * cVerts * 3 + 3 * v + k] / head.size();
  }
}

// The creature: a baked skeletal walk cycle, always turned to face you
void drawStalker(float x, float z, float bodyB, float eyeB, float phase) {
  if (cFrames == 0) return;
  int f = int(phase) % cFrames;
  float hx = cHead[3 * f], hy = cHead[3 * f + 1], hz = cHead[3 * f + 2];
  pushMatrix();
  translate(x, WALL_H, z);
  rotateY(atan2(px - x, pz - z));
  if (bodyB > 0.01) {
    float b = min(1, bodyB * 1.5);
    tint(255 * b, 190 * b, 190 * b);
    beginShape(TRIANGLES);
    texture(cTex);
    int o = f * cVerts * 3;
    for (int v = 0; v < cVerts; v++) vertex(cPos[o + 3 * v], cPos[o + 3 * v + 1], cPos[o + 3 * v + 2], cUV[2 * v], cUV[2 * v + 1]);
    endShape();
    if (face != null) {   // the wrong face, hung on the front of its head
      float fb = min(1, bodyB * 2.5);
      tint(255 * fb, 225 * fb, 225 * fb);
      beginShape();
      texture(face);
      vertex(hx - 4, hy - 5, hz + FACE_Z, 0, 0);
      vertex(hx + 4, hy - 5, hz + FACE_Z, 1, 0);
      vertex(hx + 4, hy + 5, hz + FACE_Z, 1, 1);
      vertex(hx - 4, hy + 5, hz + FACE_Z, 0, 1);
      endShape(CLOSE);
    }
    noTint();
  }
  fill(255 * eyeB, 40 * eyeB, 30 * eyeB);
  float er = (bodyB > 0.01) ? 0.32 : 0.9;   // pinpoints over the photo's eyes; bigger when only they show
  pushMatrix(); translate(hx - 1.45, hy - 0.5, hz + FACE_Z + 0.4); sphere(er); popMatrix();
  pushMatrix(); translate(hx + 1.45, hy - 0.5, hz + FACE_Z + 0.4); sphere(er); popMatrix();
  popMatrix();
}

PImage makeVignette() {
  PImage v = createImage(200, 150, ARGB);
  v.loadPixels();
  for (int y = 0; y < 150; y++) {
    for (int x = 0; x < 200; x++) {
      float d = dist(x, y, 100, 75) / 125.0;
      v.pixels[y * 200 + x] = color(255, constrain(pow(d, 2.2) * 330, 0, 255));
    }
  }
  v.updatePixels();
  return v;
}

// ------------------------------------------------------------
//  Audio: data/sfx/*.wav (44.1 kHz mono), played through Java's built-in mixer
// ------------------------------------------------------------
void loadSounds() {
  sPing    = loadSfx("ping");
  sHeart   = loadSfx("heart");
  sGrowl   = loadSfx("growl");
  sScreech = loadSfx("screech");
  sShard   = loadSfx("shard");
  sUnlock  = loadSfx("unlock");
  sHunt    = loadSfx("hunt");
  sReveal  = loadSfx("reveal");
  sPant    = loadSfx("pant");
  sCreak   = loadSfx("creak");
  sChain   = loadSfx("chain");
  for (int i = 0; i < 3; i++) sStone[i] = loadSfx("stone_" + (i + 1));
  for (int i = 0; i < 6; i++) {
    sStep[i]  = loadSfx("boot_" + (i + 1));   // your boots
    sEStep[i] = loadSfx("claw_" + (i + 1));   // its wet claws
  }
  try {
    bed = toClip(loadSfx("bed"), 0.17, 0);  // ~10 LU under the cues, so its steps are never masked
    bed.loop(Clip.LOOP_CONTINUOUSLY);
    roomTone = toClip(loadSfx("room"), 1, 0);      // always running, silent until you step into a room
    roomTone.loop(Clip.LOOP_CONTINUOUSLY);
    breath = toClip(loadSfx("breath"), 1, 0);      // its breathing, audible only when it is near
    breath.loop(Clip.LOOP_CONTINUOUSLY);
    setClip(roomTone, 0, 0);
    setClip(breath, 0, 0);
  } catch (Exception err) { }  // no audio device: silent, like play()
}

float[] loadSfx(String name) {
  try {
    AudioInputStream in = AudioSystem.getAudioInputStream(new File(dataPath("sfx/" + name + ".wav")));
    byte[] b = in.readAllBytes();
    in.close();
    float[] s = new float[b.length / 2];  // 16-bit little-endian mono
    for (int i = 0; i < s.length; i++) s[i] = (short)((b[2 * i] & 0xff) | (b[2 * i + 1] << 8)) / 32768.0;
    return s;
  } catch (Exception err) {
    println("missing sound: sfx/" + name + ".wav");
    return new float[0];
  }
}

float[] anyTake(float[][] takes) { return takes[int(random(takes.length))]; }

// Volume (0..1, relative to the clip's own level) and left/right balance of a looping clip
void setClip(Clip c, float vol, float pan) {
  if (c == null) return;
  try {
    FloatControl g = (FloatControl) c.getControl(FloatControl.Type.MASTER_GAIN);
    g.setValue(constrain(20 * log(max(vol, 0.0001)) / log(10), g.getMinimum(), 0));
    if (c.isControlSupported(FloatControl.Type.BALANCE)) ((FloatControl) c.getControl(FloatControl.Type.BALANCE)).setValue(constrain(pan, -1, 1));
  } catch (Exception err) { }
}

float panTo(float x, float z) {
  float dx = x - px, dz = z - pz, d = sqrt(dx*dx + dz*dz);
  return d < 1 ? 0 : (dx * cos(pyaw) + dz * sin(pyaw)) / d;
}

// Plays a sound from a point in the maze: quieter with distance, panned left/right
void playAt(float[] s, float x, float z, float range, float vol) {
  float d = dist(x, z, px, pz);
  play(s, vol * sq(max(0, 1 - d / range)), panTo(x, z));
}

void play(final float[] s, final float vol, final float pan) {
  if (vol < 0.01 || s.length == 0) return;
  new Thread(() -> {
    try {
      final Clip c = toClip(s, vol, pan);
      c.addLineListener(ev -> { if (ev.getType() == LineEvent.Type.STOP) c.close(); });
      c.start();
    } catch (Exception err) {
      // shortcut: no audio device means a silent game, upgrade to an on-screen notice if players hit it
    }
  }).start();
}

Clip toClip(float[] s, float vol, float pan) throws Exception {
  float gl = vol * min(1, 1 - pan), gr = vol * min(1, 1 + pan);
  byte[] b = new byte[s.length * 4];
  for (int i = 0; i < s.length; i++) {
    int l = (int)(constrain(s[i] * gl, -1, 1) * 32767);
    int r = (int)(constrain(s[i] * gr, -1, 1) * 32767);
    b[i * 4]     = (byte) l;
    b[i * 4 + 1] = (byte)(l >> 8);
    b[i * 4 + 2] = (byte) r;
    b[i * 4 + 3] = (byte)(r >> 8);
  }
  Clip c = AudioSystem.getClip();
  c.open(new AudioFormat(SR, 16, 2, true, false), b, 0, b.length);
  return c;
}

// ------------------------------------------------------------
void keyPressed() {
  if (key == ESC) key = 0;   // Processing quits on Esc unless the key is swallowed here
  boolean menuKey = keyCode == ESC || key == 'p' || key == 'P';
  if (state == 5) { menuInput(menuKey); return; }
  if (menuKey) { if (state == 1) tryOpenMenu(); return; }
  if (key == 'w' || key == 'W') kW = true;
  if (key == 's' || key == 'S') kS = true;
  if (key == 'a' || key == 'A') kA = true;
  if (key == 'd' || key == 'D') kD = true;
  if (keyCode == SHIFT) kShift = true;
  if (keyCode == CONTROL) { if (!ctrlDown && state == 1) crouch = !crouch; ctrlDown = true; }

  if (key == ' ') {
    if (state == 0) state = 1;
    else if (state == 1) ping();
  }
  if ((key == 'r' || key == 'R') && state != 1 && state != 4) {   // mid-game, a new maze is only in the menu
    generateMaze();
    reset();
  }
}

void ping() {
  if (sonarActive || sonarCD > 0) return;
  sonarActive = true;
  sonarR = 0;
  sonarX = px;
  sonarZ = pz;
  pings++;
  play(sPing, 0.7, 0);
  hearNoise(px, pz, SONAR_MAX);
}

// The menu won't open with it close by. Fumbling at it again gives you away, and it comes faster.
void tryOpenMenu() {
  if (dist(px, pz, ex, ez) >= MENU_LOCK_R) {
    state = 5;
    menuSel = 0;
    kW = kS = kA = kD = kShift = false;
    return;
  }
  if (frameCount - lastDeny < SPAM_FRAMES) {
    enemyBoost += 0.02;
    hearNoise(px, pz, Float.MAX_VALUE);   // it knows exactly where you are
    toast("IT HEARD YOU FUMBLING  +" + round(enemyBoost * 100) + "%");
  } else toast("NOT NOW. IT IS TOO CLOSE.");
  lastDeny = frameCount;
}

final String[] MENU = {"RESUME", "NEW MAZE", "QUIT"};

void menuInput(boolean menuKey) {
  if (menuKey) { state = 1; return; }
  if (keyCode == UP)   menuSel = (menuSel + MENU.length - 1) % MENU.length;
  if (keyCode == DOWN) menuSel = (menuSel + 1) % MENU.length;
  if (key == ' ' || key == ENTER || key == RETURN) {
    if (menuSel == 0) state = 1;
    else if (menuSel == 1) { generateMaze(); reset(); }
    else exit();
  }
}

void keyReleased() {
  if (key == 'w' || key == 'W') kW = false;
  if (key == 's' || key == 'S') kS = false;
  if (key == 'a' || key == 'A') kA = false;
  if (key == 'd' || key == 'D') kD = false;
  if (keyCode == SHIFT) kShift = false;
  if (keyCode == CONTROL) ctrlDown = false;
}

// Mouse look: while playing, the cursor is hidden and put back in the middle every frame,
// and how far it moved since turns the view. Anywhere else the cursor is free.
void mouseTurn() {
  GLWindow win = (GLWindow) surface.getNative();
  boolean want = state == 1 && focused;
  if (want != mouseLook) {
    mouseLook = want;
    win.setPointerVisible(!want);
    win.confinePointer(want);
    skipLook = true;
  }
  if (!mouseLook) return;
  int cx = win.getSurfaceWidth() / 2, cy = win.getSurfaceHeight() / 2;
  if (!skipLook) {
    pyaw   += (mouseX - cx) * MOUSE_SENS;
    ppitch += (mouseY - cy) * MOUSE_SENS;
  }
  skipLook = false;
  win.warpPointer(cx, cy);
  mouseX = cx;     // the warp's own move event may come late: don't count the same movement twice
  mouseY = cy;
}

// ------------------------------------------------------------
//  Stones: picked up from rubble, thrown with the left button.
//  Where one lands, it goes. The same trick on the same spot twice in a row, it doesn't.
// ------------------------------------------------------------
void mousePressed() {
  if (mouseButton != LEFT || state != 1 || stones <= 0) return;
  stones--;
  float h = cos(ppitch) * STONE_SPEED;
  float ax = px + sin(pyaw) * 10, az = pz - cos(pyaw) * 10;   // leaves your hand a little ahead of your eyes
  if (isWall(ax, az)) { ax = px; az = pz; }
  thrown.add(new float[]{ax, EYE_H + crouchH * CROUCH_DROP + 4, az,
                         sin(pyaw) * h, sin(ppitch) * STONE_SPEED - 2.5, -cos(pyaw) * h, 0});
}

void updateStones() {
  // walk past rubble to pick a stone out of it, once per pile
  for (float[] r : rocks) {
    if (stones >= STONE_MAX) break;
    if (r[9] > 0 && dist(px, pz, r[0], r[1]) < 24) {
      r[9] = 0;
      stones++;
      play(anyTake(sStone), 0.08, 0);
      if (toastT <= 0) toast("STONE  " + stones + " / " + STONE_MAX);
    }
  }
  for (int i = thrown.size() - 1; i >= 0; i--) {
    float[] t = thrown.get(i);
    boolean hit = false;
    if (isWall(t[0] + t[3], t[2])) { t[3] *= -0.4; hit = true; } else t[0] += t[3];
    if (isWall(t[0], t[2] + t[5])) { t[5] *= -0.4; hit = true; } else t[2] += t[5];
    t[1] += t[4];
    t[4] += STONE_G;
    if (t[1] < 3) { t[1] = 3; t[4] = abs(t[4]) * 0.3; hit = true; }
    if (t[1] > WALL_H - 2) {
      t[1] = WALL_H - 2;
      t[4] = -abs(t[4]) * 0.3;
      t[3] *= 0.5; t[5] *= 0.5;
      hit = true;
    }
    if (hit && t[6]++ == 0) stoneLands(t[0], t[2]);   // the first hit is the loud one; the clip has the skitter
    if (t[6] > 4 && abs(t[3]) + abs(t[5]) < 0.3) thrown.remove(i);
  }
}

void stoneLands(float x, float z) {
  playAt(anyTake(sStone), x, z, CELL * 12, 1.0);
  boolean sameTrick = dist(x, z, lureX, lureZ) < CELL * 2.5 && frameCount - lureF < FOOL_FRAMES;
  lureX = x; lureZ = z; lureF = frameCount;
  if (!sameTrick) hearNoise(x, z, STONE_NOISE);
  else if (dist(x, z, ex, ez) < STONE_NOISE && toastT <= 0) toast("IT DIDN'T FALL FOR IT");
}
