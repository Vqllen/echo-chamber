// ------------------------------------------------------------
//  UI
// ------------------------------------------------------------
PFont fTitle, fBody, fMono;
String toastText = "";
int toastT = 0;
int playFrames = 0, pings = 0;
float walked = 0;

// Fonts are built large so they stay sharp when the UI is scaled up for a big window.
// The first of these fonts the machine has, so it looks right on Windows, macOS and Linux alike
PFont pickFont(String[] names, float size) {
  java.util.HashSet<String> have = new java.util.HashSet<String>(java.util.Arrays.asList(PFont.list()));
  for (String n : names) if (have.contains(n)) return createFont(n, size, true);
  return createFont("SansSerif", size, true);
}

void loadFonts() {
  fTitle = pickFont(new String[]{"Georgia Bold", "Georgia-Bold", "Times New Roman Bold", "DejaVu Serif Bold", "Serif.bold"}, 144);
  fBody  = pickFont(new String[]{"Georgia Italic", "Georgia-Italic", "Times New Roman Italic", "DejaVu Serif Italic", "Serif.italic"}, 48);
  fMono  = pickFont(new String[]{"Consolas", "Menlo", "DejaVu Sans Mono", "Courier New", "Monospaced"}, 48);
}

void toast(String s) { toastText = s; toastT = 150; }

// The UI is laid out for a 1024x768 screen and scaled to fit the window, keeping its proportions;
// uiW and uiH are the window's size in those layout units (one of them is 1024 or 768, the other larger).
float uiS = 1, uiW = 1024, uiH = 768;

void begin2D() {
  hint(DISABLE_DEPTH_TEST);
  camera(width / 2.0, height / 2.0, (height / 2.0) / tan(PI * 30.0 / 180.0),
         width / 2.0, height / 2.0, 0, 0, 1, 0);
  uiS = min(width / 1024.0, height / 768.0);
  uiW = width / uiS;
  uiH = height / uiS;
  scale(uiS);
  noStroke();
  noTint();
}

// Text spaced out letter by letter, centred on x
void spaced(String s, float x, float y, float gap) {
  float w = 0;
  for (int i = 0; i < s.length(); i++) w += textWidth(s.charAt(i)) + (i < s.length() - 1 ? gap : 0);
  float cx = x - w / 2;
  textAlign(LEFT, CENTER);
  for (int i = 0; i < s.length(); i++) { text(s.charAt(i), cx, y); cx += textWidth(s.charAt(i)) + gap; }
}

void keycap(String k, float x, float y) {
  textFont(fMono, 13);
  float w = max(26, textWidth(k) + 14);
  stroke(200, 210, 225, 140);
  strokeWeight(1);
  fill(20, 24, 30, 220);
  rect(x, y - 13, w, 26, 5);
  noStroke();
  fill(220, 228, 240);
  textAlign(CENTER, CENTER);
  text(k, x + w / 2, y - 1);
}

// A row of keycaps and labels, centred on the screen; returns nothing, draws in place
void keyRow(String[][] items, float y) {
  textFont(fMono, 13);
  float total = 0;
  for (String[] it : items) {
    for (int i = 0; i < it.length - 1; i++) total += max(26, textWidth(it[i]) + 14) + 4;
    total += textWidth(it[it.length - 1]) + 30;
  }
  float x = uiW / 2 - total / 2;
  for (String[] it : items) {
    for (int i = 0; i < it.length - 1; i++) { keycap(it[i], x, y); textFont(fMono, 13); x += max(26, textWidth(it[i]) + 14) + 4; }
    fill(150, 160, 175);
    textAlign(LEFT, CENTER);
    text(it[it.length - 1], x + 4, y - 1);
    x += textWidth(it[it.length - 1]) + 30;
  }
}

void darken(float a) {
  // top and bottom darker than the middle, like a lens closing in
  beginShape(QUADS);
  fill(0, a); vertex(0, 0); vertex(uiW, 0);
  fill(0, a * 0.75); vertex(uiW, uiH / 2); vertex(0, uiH / 2);
  fill(0, a * 0.75); vertex(0, uiH / 2); vertex(uiW, uiH / 2);
  fill(0, a); vertex(uiW, uiH); vertex(0, uiH);
  endShape();
}

void title(String s, float y, color c) {
  textFont(fTitle, 64);
  // a faint split into red and cyan now and then, as if the signal is failing
  if (random(1) < 0.06) {
    float o = random(2, 5);
    fill(255, 40, 60, 120); spaced(s, uiW / 2 - o, y, 10);
    fill(60, 200, 255, 120); spaced(s, uiW / 2 + o, y, 10);
  }
  fill(c);
  spaced(s, uiW / 2, y, 10);
}

void drawTitleScreen() {
  begin2D();
  darken(215);
  title("ECHO CHAMBER", uiH * 0.26, color(232, 228, 220));
  stroke(180, 60, 60, 160);
  strokeWeight(1);
  line(uiW / 2 - 170, uiH * 0.26 + 48, uiW / 2 + 170, uiH * 0.26 + 48);
  noStroke();
  textFont(fBody, 20);
  fill(190, 185, 180);
  textAlign(CENTER, CENTER);
  text("It is blind. It hunts by sound.", uiW / 2, uiH * 0.26 + 82);

  String[][] cols = {
    {"PING", "Space sends a sonar wave.\nYou see the maze.\nIt hears where you are."},
    {"HIDE", "Walking is silent, sprinting\nis loud. Crouch and it can't\nfeel you near. For a while."},
    {"ESCAPE", "Find " + SHARDS + " shards.\nThen find the hatch\nand get out."}
  };
  float cw = 210, y0 = uiH * 0.50;
  for (int i = 0; i < 3; i++) {
    float cx = uiW / 2 + (i - 1) * (cw + 20);
    fill(255, 255, 255, 10);
    rect(cx - cw / 2, y0 - 26, cw, 118, 6);
    textFont(fMono, 13);
    fill(i == 0 ? color(110, 180, 255) : i == 1 ? color(230, 200, 120) : color(120, 230, 160));
    textAlign(CENTER, CENTER);
    spaced(cols[i][0], cx, y0 - 6, 4);
    textFont(fMono, 13);
    fill(175, 180, 190);
    textAlign(CENTER, TOP);
    textLeading(19);
    text(cols[i][1], cx, y0 + 16);
  }

  keyRow(new String[][]{{"W", "A", "S", "D", "move"}, {"SHIFT", "sprint"}, {"MOUSE", "look"}, {"LMB", "throw"}, {"SPACE", "ping"}, {"CTRL", "crouch"}, {"ESC", "menu"}}, uiH * 0.75);

  float p = 0.55 + 0.45 * sin(frameCount * 0.07);
  textFont(fMono, 15);
  fill(230, 230, 230, 255 * p);
  spaced("PRESS SPACE TO BEGIN", uiW / 2, uiH * 0.85, 3);
  textFont(fMono, 12);
  fill(120, 125, 135);
  textAlign(CENTER, CENTER);
  text("headphones on: it is always somewhere to your left or right", uiW / 2, uiH - 28);
  hint(ENABLE_DEPTH_TEST);
}

void drawHUD2D() {
  begin2D();

  // Darkness closes in at the edges; the heartbeat pulses it red
  tint(0, 0, 0, 255);
  image(vignette, 0, 0, uiW, uiH);
  if (pulse > 0.02) {
    tint(150, 0, 0, pulse * 170);
    image(vignette, 0, 0, uiW, uiH);
  }
  noTint();

  if (state == 4 && dieT < 4) {
    fill(255, 220);
    rect(0, 0, uiW, uiH);
  }

  if (state == 1) {
    // a pinpoint, nothing more
    fill(255, 150);
    ellipse(uiW / 2, uiH / 2, 3, 3);

    // shards, top left: one diamond each
    textFont(fMono, 12);
    textAlign(LEFT, CENTER);
    boolean open = collected == shardsNeeded;
    if (!open) {
      fill(150, 170, 195, 200);
      text("SHARDS", 24, 28);
      for (int i = 0; i < shardsNeeded; i++) {
        float x = 92 + i * 22, y = 28;
        if (i < collected) { fill(130, 210, 255); noStroke(); }
        else { noFill(); stroke(130, 160, 200, 150); strokeWeight(1.2); }
        quad(x, y - 8, x + 6, y, x, y + 8, x - 6, y);
        noStroke();
      }
    } else {
      float p = 0.6 + 0.4 * sin(frameCount * 0.12);
      fill(120, 255, 170, 255 * p);
      text("THE HATCH IS OPEN. RUN.", 24, 28);
    }

    // stones, under the shards: filled dots for the ones you hold
    textFont(fMono, 12);
    textAlign(LEFT, CENTER);
    fill(150, 170, 195, 200);
    text("STONES", 24, 50);
    for (int i = 0; i < STONE_MAX; i++) {
      if (i < stones) { fill(200, 190, 170); noStroke(); }
      else { noFill(); stroke(150, 160, 180, 130); strokeWeight(1.2); }
      ellipse(92 + i * 22, 50, 8, 8);
      noStroke();
    }

    // how much faster your fumbling has made it
    if (enemyBoost > 0) {
      textFont(fMono, 11);
      textAlign(LEFT, CENTER);
      fill(255, 90, 90, 200);
      text("IT MOVES " + round(enemyBoost * 100) + "% FASTER", 24, 72);
    }

    // crouched, bottom left: turns red as it gets close to noticing you
    if (crouchH > 0.5) {
      textFont(fMono, 12);
      textAlign(LEFT, CENTER);
      fill(lerpColor(color(170, 180, 195, 190), color(255, 70, 70, 230), exposure));
      text(exposure > 0.5 ? "CROUCHED. HOLD STILL." : "CROUCHED", 24, uiH - 30);
    }

    // sonar, bottom right: a ring that refills
    float cx = uiW - 56, cy = uiH - 56, r = 24;
    noFill();
    strokeWeight(3);
    stroke(255, 30);
    ellipse(cx, cy, r * 2, r * 2);
    if (sonarActive) {
      stroke(110, 180, 255, 220);
      ellipse(cx, cy, r * 2, r * 2);
      stroke(110, 180, 255, map(sonarR, 0, SONAR_MAX, 200, 0));
      strokeWeight(1.5);
      float rr = map(sonarR, 0, SONAR_MAX, 4, r * 1.9);
      ellipse(cx, cy, rr * 2, rr * 2);
    } else if (sonarCD > 0) {
      stroke(110, 140, 180, 160);
      strokeCap(SQUARE);
      arc(cx, cy, r * 2, r * 2, -HALF_PI, -HALF_PI + TWO_PI * (1 - sonarCD / (float)SONAR_CD_FRM));
      strokeCap(ROUND);
    } else {
      stroke(110, 180, 255, 200 + 55 * sin(frameCount * 0.1));
      ellipse(cx, cy, r * 2, r * 2);
    }
    noStroke();
    fill(sonarCD > 0 && !sonarActive ? color(110, 120, 140) : color(170, 210, 255));
    textFont(fMono, 10);
    textAlign(CENTER, CENTER);
    text(sonarCD > 0 && !sonarActive ? "..." : "PING", cx, cy);

    // stamina, bottom centre: only shown while it is not full
    if (stamina < 0.999) {
      float w = 200, a = winded ? 220 : 150;
      fill(255, 25);
      rect(uiW / 2 - w / 2, uiH - 34, w, 4, 2);
      fill(winded ? color(255, 80, 80, a) : color(225, 215, 190, a));
      rect(uiW / 2 - w / 2, uiH - 34, w * stamina, 4, 2);
      if (winded) {
        textFont(fMono, 11);
        fill(255, 90, 90, 200);
        textAlign(CENTER, BOTTOM);
        text("WINDED", uiW / 2, uiH - 40);
      }
    }

    // what just happened, top centre
    if (toastT > 0) {
      toastT--;
      float a = min(1, toastT / 30.0) * min(1, (150 - toastT) / 12.0);
      textFont(fMono, 15);
      fill(235, 230, 220, 255 * a);
      spaced(toastText, uiW / 2, 70, 3);
    }
  }
  hint(ENABLE_DEPTH_TEST);
}

void drawEndScreen(boolean won) {
  begin2D();
  darken(238);
  title(won ? "YOU ESCAPED" : "IT FOUND YOU", uiH * 0.3, won ? color(140, 240, 180) : color(240, 80, 95));
  textFont(fBody, 20);
  fill(190, 185, 180);
  textAlign(CENTER, CENTER);
  text(won ? "The hatch slams shut behind you. Below, something listens." : "You made a sound. That was enough.", uiW / 2, uiH * 0.3 + 64);

  int secs = playFrames / 60;
  String[][] stats = {
    {"TIME", nf(secs / 60, 1) + ":" + nf(secs % 60, 2)},
    {"SHARDS", collected + " / " + shardsNeeded},
    {"PINGS", str(pings)},
    {"WALKED", int(walked / CELL * 3) + " m"}
  };
  float bw = 130, y = uiH * 0.55;
  for (int i = 0; i < stats.length; i++) {
    float cx = uiW / 2 + (i - 1.5) * (bw + 14);
    fill(255, 255, 255, 18);
    rect(cx - bw / 2, y - 34, bw, 72, 6);
    textFont(fMono, 11);
    fill(130, 140, 155);
    textAlign(CENTER, CENTER);
    spaced(stats[i][0], cx, y - 14, 3);
    textFont(fMono, 22);
    fill(230, 228, 222);
    textAlign(CENTER, CENTER);
    text(stats[i][1], cx, y + 12);
  }
  float p = 0.55 + 0.45 * sin(frameCount * 0.07);
  textFont(fMono, 15);
  fill(230, 230, 230, 255 * p);
  spaced("PRESS R FOR A NEW MAZE", uiW / 2, uiH * 0.78, 3);
  hint(ENABLE_DEPTH_TEST);
}

void drawPauseMenu() {
  begin2D();
  darken(225);
  textFont(fTitle, 44);
  fill(232, 228, 220);
  spaced("PAUSED", uiW / 2, uiH * 0.3, 8);
  textFont(fBody, 18);
  fill(170, 165, 160);
  textAlign(CENTER, CENTER);
  text("It is still out there. It is waiting for a sound.", uiW / 2, uiH * 0.3 + 50);
  for (int i = 0; i < MENU.length; i++) {
    float y = uiH * 0.48 + i * 52;
    boolean on = i == menuSel;
    if (on) {
      fill(255, 255, 255, 18);
      rect(uiW / 2 - 130, y - 20, 260, 40, 6);
      fill(180, 60, 60);
      quad(uiW / 2 - 112, y - 5, uiW / 2 - 106, y, uiW / 2 - 112, y + 5, uiW / 2 - 118, y);
    }
    textFont(fMono, 18);
    fill(on ? color(240, 236, 228) : color(130, 135, 145));
    spaced(MENU[i], uiW / 2, y - 1, 4);
  }
  keyRow(new String[][]{{"↑", "↓", "choose"}, {"SPACE", "select"}, {"ESC", "resume"}}, uiH * 0.82);
  hint(ENABLE_DEPTH_TEST);
}
