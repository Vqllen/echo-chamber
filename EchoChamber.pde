// ============================================================
//  ECHO CHAMBER 3D v4 — it is blind, it hunts by sound
//  WASD move · SHIFT sprint · ←→↑↓ look · SPACE ping · R new maze
// ============================================================

import javax.sound.sampled.*;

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
final float SPRINT_NOISE = CELL * 2.5;
final int   SHARDS       = 3;

final float SONAR_MAX    = 420;    // also how far away it hears the ping
final float SONAR_SPEED  = 10;
final int   SONAR_CD_FRM = 80;

final float WALL_MIN_LIT = 0.12;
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
float sonarR = 0;
int sonarCD = 0;

float stamina = 1;
boolean winded = false;
int pStepTimer = 0;
float heartTimer = 0, pulse = 0, fear = 0;
int dieT = 0;

PImage vignette;
PImage face;               // data/face.png; falls back to a plain head if missing
float[] sPing, sHeart, sGrowl, sScreech, sShard, sUnlock, sHunt, sReveal, sPant, sCreak, sChain;
float[][] sStep = new float[6][], sEStep = new float[6][];  // takes, so repeats don't sound copied
Clip bed;
int phantomT = 0;          // frames until the next false-alarm sound

boolean kW, kS, kA, kD, kLeft, kRight, kUp, kDown, kShift;
int state = 0;             // 0 title · 1 play · 2 won · 3 lost · 4 being caught

// ------------------------------------------------------------
void setup() {
  size(800, 600, P3D);
  loadSounds();
  vignette = makeVignette();
  face = loadImage("face.png");
  textureMode(NORMAL);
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
  pStepTimer = 0;
  heartTimer = 0;
  pulse = 0;
  fear = 0;
  dieT = 0;
  phantomT = 900;

  kW = kS = kA = kD = kShift = false;
  kLeft = kRight = kUp = kDown = false;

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
  for (int i = 0; i < min(SHARDS, ends.size()); i++) {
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
  for (int i = 0; i < 3; i++) {
    float cx = (int(random(MAZE_N)) * 2 + 1.5) * CELL;
    float cz = (int(random(MAZE_N)) * 2 + 1.5) * CELL;
    float d = dist(cx, cz, px, pz);
    if (d < best) { best = d; etx = cx; etz = cz; }
  }
  pathTimer = 0;
}

// Any noise within range pulls it to where the noise was made
void hearNoise(float x, float z, float range) {
  if (state != 1 || dist(x, z, ex, ez) > range) return;
  if (eState == 0) playAt(sGrowl, ex, ez, CELL * 14, 0.8);  // you hear it notice
  if (eState < 2) eState = 1;
  etx = x;
  etz = z;
  linger = 0;
  pathTimer = 0;
}

// ------------------------------------------------------------
void draw() {
  background(0);
  if (state == 1 || state == 4) update();

  render3D();
  drawHUD2D();

  if (state == 0) drawOverlay("ECHO CHAMBER",
      "It is blind. It hunts by sound.\n"
    + "Anything your ping can reach can hear it. Sprinting is loud. Walking is silent.\n"
    + "Find " + shardsNeeded + " shards, then find the exit.\n\n"
    + "WASD move · SHIFT sprint · ←→ turn · ↑↓ look · SPACE ping · headphones on\n\n"
    + "SPACE to begin",
      color(180, 220, 255));
  else if (state == 2) drawOverlay("YOU ESCAPED", "R for a new maze", color(120, 255, 170));
  else if (state == 3) drawOverlay("IT FOUND YOU", "R for a new maze", color(255, 90, 110));
}

void update() {
  if (state == 4) { updateDeath(); return; }

  movePlayer();
  updateSonar();
  updateEnemy();
  updateShards();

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
  boolean sprint = kShift && moving && !winded;
  stamina = constrain(stamina + (sprint ? -1 / 150.0 : 1 / 360.0), 0, 1);
  float spd = sprint ? SPRINT_SPEED : WALK_SPEED;

  float mx = 0, mz = 0;
  if (kW) { mx += fwdX; mz += fwdZ; }
  if (kS) { mx -= fwdX; mz -= fwdZ; }
  if (kD) { mx += rgtX; mz += rgtZ; }
  if (kA) { mx -= rgtX; mz -= rgtZ; }
  if ((kW || kS) && (kA || kD)) { mx *= 0.707; mz *= 0.707; }
  mx *= spd;
  mz *= spd;

  if (!hitsWall(px + mx, pz, PLAYER_R)) px += mx;
  if (!hitsWall(px, pz + mz, PLAYER_R)) pz += mz;

  if (moving && --pStepTimer <= 0) {
    pStepTimer = sprint ? 14 : 26;
    play(anyTake(sStep), sprint ? 0.6 : 0.2, 0);
    if (sprint) hearNoise(px, pz, SPRINT_NOISE);
  }

  if (kLeft)  pyaw -= 0.035;
  if (kRight) pyaw += 0.035;
  if (kUp)    ppitch -= 0.025;
  if (kDown)  ppitch += 0.025;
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
      if (wallGrid[idx] == 0) continue;
      float d = d3(px, EYE_H, pz, gxi * CELL + CELL * 0.5, WALL_H * 0.5, gzi * CELL + CELL * 0.5);
      if (d > r0 && d < r1) litGrid[idx] = 1.0;
    }
  }

  float dg = d3(px, EYE_H, pz, gx, EYE_H, gz);
  if (dg > r0 && dg < r1) gLit = 1.0;

  // Freeze a snapshot of where it stood: the echo is already out of date
  float de = d3(px, EYE_H, pz, ex, EYE_H, ez);
  if (de > r0 && de < r1) {
    if (eLit < 0.5) playAt(sReveal, ex, ez, Float.MAX_VALUE, 0.5);  // once per ping that finds it
    eLit = 1.0; elx = ex; elz = ez;
  }

  for (float[] s : shards) {
    float ds = d3(px, EYE_H, pz, s[0], EYE_H, s[1]);
    if (ds > r0 && ds < r1) s[2] = 1.0;
  }
}

void updateEnemy() {
  float pd = dist(px, pz, ex, ez);
  if (pd < SENSE_R) {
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
            * (enraged ? 1.25 : 1);
  boolean toGoal = enemyPath.isEmpty();
  float tx = toGoal ? etx : enemyPath.get(0).x;
  float tz = toGoal ? etz : enemyPath.get(0).y;
  float dx = tx - ex, dz = tz - ez;
  float dd = sqrt(dx*dx + dz*dz);
  if (dd > spd) {
    ex += dx / dd * spd;
    ez += dz / dd * spd;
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
  float nd = lerp(d, 24, 0.3);  // settle at face distance, however close it caught you
  ex = px + (ex - px) / d * nd;
  ez = pz + (ez - pz) / d * nd;
  ppitch = lerp(ppitch, -atan2(EYE_H - 11 - min(dieT, 18), nd), 0.2);  // track its eyes as it bends down
  pulse = 1;
  if (dieT > 75) state = 3;
}

// ------------------------------------------------------------
void render3D() {
  float fwdX = sin(pyaw) * cos(ppitch);
  float fwdY = sin(ppitch);
  float fwdZ = -cos(pyaw) * cos(ppitch);

  float shake = state == 4 ? 2.5 : 0;
  float cx0 = px + random(-shake, shake), cy0 = EYE_H + random(-shake, shake);

  perspective(PI / 3.0, width / (float)height, 1.0, 3000);
  camera(cx0, cy0, pz,
         cx0 + fwdX * 100, cy0 + fwdY * 100, pz + fwdZ * 100,
         0, 1, 0);

  noStroke();

  // When it is near, the faint glow around you stutters and the walls turn cold-red
  float glow = (fear > 0.4 && random(1) < fear * 0.25) ? 0.35 : 1;

  for (int gzi = 0; gzi < GH; gzi++) {
    for (int gxi = 0; gxi < GW; gxi++) {
      int idx = gzi * GW + gxi;
      if (wallGrid[idx] == 0) continue;

      float cx = gxi * CELL + CELL * 0.5;
      float cz = gzi * CELL + CELL * 0.5;
      float hDist = dist(px, pz, cx, cz);

      float b = WALL_MIN_LIT;
      if (hDist < CELL * 1.5) {
        b = max(b, map(hDist, CELL * 0.3, CELL * 1.5, 0.5, WALL_MIN_LIT) * glow);
      }
      b = max(b, litGrid[idx]);

      pushMatrix();
      translate(cx, WALL_H * 0.5, cz);
      fill(140 * b + 60 * fear * b, 200 * b * (1 - 0.5 * fear), 255 * b * (1 - 0.6 * fear));
      box(CELL, WALL_H, CELL);
      popMatrix();
    }
  }

  // Exit: grey while locked, green once every shard is taken
  boolean open = collected == shardsNeeded;
  float gb = gLit;
  if (open && dist(px, pz, gx, gz) < CELL * 2.5) gb = max(gb, 0.6);
  if (gb > 0.01) {
    pushMatrix();
    translate(gx, EYE_H, gz);
    if (open) fill(120 * gb, 255 * gb, 170 * gb);
    else fill(70 * gb, 80 * gb, 90 * gb);
    sphere(14);
    popMatrix();
  }

  for (float[] s : shards) {
    float sb = max(s[2], map(constrain(dist(px, pz, s[0], s[1]), CELL, CELL * 2), CELL, CELL * 2, 0.8, 0));
    if (sb < 0.01) continue;
    pushMatrix();
    translate(s[0], EYE_H + sin(frameCount * 0.05) * 3, s[1]);
    rotateY(frameCount * 0.03);
    rotateX(QUARTER_PI);
    fill(200 * sb, 230 * sb, 255 * sb);
    box(8);
    popMatrix();
  }

  // What the ping saw: a frozen afterimage. The real one has already moved.
  if (eLit > 0.01) drawStalker(elx, elz, eLit, eLit);

  // The real one: only its eyes in the dark, and only when close
  float edist = dist(px, pz, ex, ez);
  if (state == 4) {
    pushMatrix();
    translate(0, min(dieT, 18), 0);  // it bends down until its face is level with yours
    drawStalker(ex, ez, 0.3, 1);  // near-black silhouette, only the eyes burn
    popMatrix();
  }
  else if (edist < CELL * 3 && frameCount % 140 > 7) {
    drawStalker(ex, ez, 0, map(edist, CELL * 3, CELL, 0.05, 1));
  }

  if (sonarActive) {
    pushMatrix();
    translate(px, EYE_H, pz);
    noFill();
    float a = map(sonarR, 0, SONAR_MAX, 150, 0);
    stroke(100, 180, 255, a);
    strokeWeight(2);
    drawWireSphere(sonarR, 24);
    popMatrix();
    noStroke();
  }
}

// A tall thin figure, taller than you, always turned to face you
void drawStalker(float x, float z, float bodyB, float eyeB) {
  pushMatrix();
  translate(x, 0, z);
  rotateY(atan2(px - x, pz - z));
  if (bodyB > 0.01) {
    fill(150 * bodyB, 30 * bodyB, 45 * bodyB);
    pushMatrix(); translate(0, 45, 0); box(9, 50, 7); popMatrix();     // body
    pushMatrix(); translate(-7, 42, 1); box(2.5, 48, 2.5); popMatrix(); // arms hang
    pushMatrix(); translate( 7, 42, 1); box(2.5, 48, 2.5); popMatrix(); // past its knees
    if (face == null) {
      pushMatrix(); translate(0, 12, 0); sphere(7); popMatrix();        // head
    } else {
      // A flat human face sat straight on the shoulders, no neck
      float fb = min(1, bodyB * 2.5);
      tint(255 * fb, 225 * fb, 225 * fb);
      beginShape();
      texture(face);
      vertex(-7,  3, 3.6, 0, 0);
      vertex( 7,  3, 3.6, 1, 0);
      vertex( 7, 21, 3.6, 1, 1);
      vertex(-7, 21, 3.6, 0, 1);
      endShape(CLOSE);
      noTint();
    }
  }
  // Red eyes: big in the dark, pinpoint pupils once the face is visible
  float eyeX = face == null ? 2.6 : 2.35, eyeY = face == null ? 11 : 12.3, eyeZ = face == null ? 6.3 : 3.9;
  float eyeR = (face != null && bodyB > 0.01) ? 0.55 : 1.0;
  fill(255 * eyeB, 40 * eyeB, 30 * eyeB);
  pushMatrix(); translate(-eyeX, eyeY, eyeZ); sphere(eyeR); popMatrix();
  pushMatrix(); translate( eyeX, eyeY, eyeZ); sphere(eyeR); popMatrix();
  popMatrix();
}

void drawWireSphere(float r, int seg) {
  for (int axis = 0; axis < 3; axis++) {
    pushMatrix();
    if (axis == 1) rotateX(HALF_PI);
    else if (axis == 2) rotateY(HALF_PI);
    beginShape();
    for (int i = 0; i <= seg; i++) {
      float a = TWO_PI * i / seg;
      vertex(cos(a) * r, sin(a) * r, 0);
    }
    endShape();
    popMatrix();
  }
}

// ------------------------------------------------------------
void drawHUD2D() {
  hint(DISABLE_DEPTH_TEST);
  camera(width / 2.0, height / 2.0, (height / 2.0) / tan(PI * 30.0 / 180.0),
         width / 2.0, height / 2.0, 0,
         0, 1, 0);

  // Darkness closes in at the edges; the heartbeat pulses it red
  tint(0, 0, 0, 255);
  image(vignette, 0, 0, width, height);
  if (pulse > 0.02) {
    tint(150, 0, 0, pulse * 170);
    image(vignette, 0, 0, width, height);
  }
  noTint();

  if (state == 4 && dieT < 4) {
    fill(255, 220);
    rect(0, 0, width, height);
  }

  stroke(255, 100);
  strokeWeight(1);
  line(width/2 - 5, height/2, width/2 + 5, height/2);
  line(width/2, height/2 - 5, width/2, height/2 + 5);
  noStroke();

  if (state == 1) {
    textSize(12);
    textAlign(LEFT, TOP);
    if (collected < shardsNeeded) {
      fill(170, 200, 230, 200);
      text("SHARDS " + collected + " / " + shardsNeeded, 12, 12);
    } else {
      fill(120, 255, 170);
      text("THE EXIT IS OPEN. IT KNOWS.", 12, 12);
    }

    textAlign(RIGHT, TOP);
    if (sonarActive) {
      fill(100, 180, 255);
      text("PING", width - 12, 12);
    } else if (sonarCD > 0) {
      fill(90);
      text("recharge " + nf(map(sonarCD, 0, SONAR_CD_FRM, 0, 1), 1, 1), width - 12, 12);
    } else {
      fill(120, 255, 170);
      text("READY", width - 12, 12);
    }

    if (stamina < 1) {
      fill(winded ? color(255, 80, 80, 180) : color(200, 200, 200, 120));
      rect(width / 2 - 60, height - 20, 120 * stamina, 3);
    }
  }
  hint(ENABLE_DEPTH_TEST);
}

void drawOverlay(String title, String sub, color c) {
  hint(DISABLE_DEPTH_TEST);
  camera(width / 2.0, height / 2.0, (height / 2.0) / tan(PI * 30.0 / 180.0),
         width / 2.0, height / 2.0, 0,
         0, 1, 0);
  noStroke();
  fill(0, 200);
  rect(0, 0, width, height);
  textAlign(CENTER, CENTER);
  fill(c);
  textSize(40);
  text(title, width / 2, height / 2 - 80);
  fill(220);
  textSize(13);
  text(sub, width / 2, height / 2 + 20);
  hint(ENABLE_DEPTH_TEST);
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
  for (int i = 0; i < 6; i++) {
    sStep[i]  = loadSfx("step_" + (i + 1));
    sEStep[i] = loadSfx("estep_" + (i + 1));
  }
  try {
    bed = toClip(loadSfx("bed"), 0.17, 0);  // ~10 LU under the cues, so its steps are never masked
    bed.loop(Clip.LOOP_CONTINUOUSLY);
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

// Plays a sound from a point in the maze: quieter with distance, panned left/right
void playAt(float[] s, float x, float z, float range, float vol) {
  float dx = x - px, dz = z - pz;
  float d = sqrt(dx*dx + dz*dz);
  float pan = d < 1 ? 0 : (dx * cos(pyaw) + dz * sin(pyaw)) / d;
  play(s, vol * sq(max(0, 1 - d / range)), pan);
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
  if (key == 'w' || key == 'W') kW = true;
  if (key == 's' || key == 'S') kS = true;
  if (key == 'a' || key == 'A') kA = true;
  if (key == 'd' || key == 'D') kD = true;
  if (keyCode == LEFT)  kLeft  = true;
  if (keyCode == RIGHT) kRight = true;
  if (keyCode == UP)    kUp    = true;
  if (keyCode == DOWN)  kDown  = true;
  if (keyCode == SHIFT) kShift = true;

  if (key == ' ') {
    if (state == 0) state = 1;
    else if (state == 1 && !sonarActive && sonarCD <= 0) {
      sonarActive = true;
      sonarR = 0;
      play(sPing, 0.7, 0);
      hearNoise(px, pz, SONAR_MAX);
    }
  }
  if (key == 'r' || key == 'R') {
    generateMaze();
    reset();
  }
}

void keyReleased() {
  if (key == 'w' || key == 'W') kW = false;
  if (key == 's' || key == 'S') kS = false;
  if (key == 'a' || key == 'A') kA = false;
  if (key == 'd' || key == 'D') kD = false;
  if (keyCode == LEFT)  kLeft  = false;
  if (keyCode == RIGHT) kRight = false;
  if (keyCode == UP)    kUp    = false;
  if (keyCode == DOWN)  kDown  = false;
  if (keyCode == SHIFT) kShift = false;
}
