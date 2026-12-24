/* ADI'S SCRIPT VAULT: accounts, profiles, admin user list. Load after the main script. */
(() => {
"use strict";
const V = window.vault, c = V && V.client;
if (!c) return;
const $ = id => document.getElementById(id);
const say = (id, text, ok) => V.showMessage(id, text, ok ? "success" : "error");

// 12 built-in neon avatars: 12 hues, 6 shapes, 2 core sizes
const av = n => {
  const k = 3 + (n - 1) % 6;
  const pts = Array.from({ length: k }, (_, i) => {
    const a = i * 2 * Math.PI / k - Math.PI / 2;
    return (32 + 18 * Math.cos(a)).toFixed(1) + "," + (32 + 18 * Math.sin(a)).toFixed(1);
  }).join(" ");
  return `<svg viewBox="0 0 64 64" class="av" style="color:hsl(${(n - 1) * 30} 95% 65%)" role="img" aria-label="Avatar ${n}"><circle cx="32" cy="32" r="29" fill="#120a24" stroke="currentColor" stroke-width="3"/><polygon points="${pts}" fill="none" stroke="currentColor" stroke-width="3" stroke-linejoin="round"/><circle cx="32" cy="32" r="${n > 6 ? 6 : 3}" fill="currentColor"/></svg>`;
};

const modal = (id, title, body) => document.body.insertAdjacentHTML("beforeend",
  `<div class="modalback" id="${id}"><div class="modal"><div class="modalhead"><h3>${title}</h3><button type="button" class="xbtn" data-vclose="${id}" aria-label="Close">✕</button></div>${body}</div></div>`);
const field = (id, label, type, extra = "") =>
  `<div class="formrow"><label for="${id}">${label}</label><input class="field" id="${id}" type="${type}" ${extra}></div>`;
const btn = (id, text, cls = "ghost small") => `<button type="button" class="btn ${cls}" id="${id}">${text}</button>`;

modal("signupModal", "CREATE ACCOUNT", `<form id="suForm">
  ${field("suName", "USERNAME", "text", 'required maxlength="20" pattern="[A-Za-z][A-Za-z0-9_]{2,19}" autocomplete="nickname"')}
  <p class="hint" id="suHint">3–20 letters, numbers or _. Start with a letter.</p>
  ${field("suEmail", "EMAIL", "email", 'required autocomplete="email"')}
  ${field("suPass", "PASSWORD", "password", 'required minlength="8" autocomplete="new-password"')}
  <div class="message" id="suMsg"></div><button class="btn" id="suBtn">Create account</button></form>`);
modal("profileModal", "YOUR PROFILE", `<div class="vhead"><span id="pfAv"></span><div><strong id="pfName"></strong><p class="hint"><span id="pfId"></span><br>Joined <span id="pfDate"></span></p></div></div>
  <div class="vavatars" id="pfGrid"></div>
  ${field("pfNew", "NEW USERNAME (once every 30 days)", "text", 'maxlength="20"')}${btn("pfRename", "Change username")}
  <br><br>${field("pfPass", "PASSWORD (only needed to delete your account)", "password", 'autocomplete="current-password"')}
  <div class="message" id="pfMsg"></div>
  <div class="adminactions">${btn("pfReset", "Email me a password reset")}${btn("pfOut", "Log out")}${btn("pfDel", "Delete account", "danger small")}</div>`);
modal("usersModal", "USERS", `<input class="field" id="usQ" placeholder="Search username or Player ID" aria-label="Search users"><p class="hint" id="usStats"></p><div id="usList"></div>`);

$("loginForm").insertAdjacentHTML("afterend",
  `<p class="vcenter">${btn("goSignup", "Create account")}<button type="button" class="btn ghost small" data-vclose="loginModal">Continue as guest</button></p>`);
document.querySelector("#adminBar .adminactions").insertAdjacentHTML("afterbegin", btn("usersBtn", "USERS", ""));

const mine = ["signupModal", "profileModal", "usersModal"];
document.addEventListener("click", e => {
  const x = e.target.closest("[data-vclose]");
  if (x) V.closeModal(x.dataset.vclose);
  else if (mine.includes(e.target.id)) V.closeModal(e.target.id);
});

let me = null, timer;
async function load(session) {
  me = null;
  if (!session) return;
  const { data } = await c.from("profiles").select("*").eq("id", session.user.id).maybeSingle();
  if (!data) return;
  if (data.status !== "active") { await c.auth.signOut(); V.toast("This account is suspended."); return; }
  me = data;
}
function paint() {
  $("pfAv").innerHTML = av(me.avatar);
  $("pfName").textContent = me.username;
  $("pfId").textContent = me.player_id;
  $("pfDate").textContent = new Date(me.created_at).toLocaleDateString();
  $("pfGrid").innerHTML = Array.from({ length: 12 }, (_, i) =>
    `<button type="button" class="vpick${i + 1 === me.avatar ? " on" : ""}" data-av="${i + 1}">${av(i + 1)}</button>`).join("");
}
window.vaultProfile = async () => {
  const { data: { session } } = await c.auth.getSession();
  await load(session);
  if (!me) { V.toast("Profile unavailable right now."); return; }
  V.clearMessage("pfMsg"); $("pfPass").value = ""; paint(); V.openModal("profileModal");
};

$("pfGrid").onclick = async e => {
  const b = e.target.closest("[data-av]");
  if (!b) return;
  const avatar = Number(b.dataset.av);
  const { error } = await c.from("profiles").update({ avatar }).eq("id", me.id);
  if (error) return say("pfMsg", error.message);
  me.avatar = avatar; paint();
};
$("pfRename").onclick = async () => {
  const n = $("pfNew").value.trim();
  const { error } = await c.rpc("change_username", { n });
  if (error) return say("pfMsg", error.message);
  me.username = n; paint(); say("pfMsg", "Username changed.", true);
};
$("pfReset").onclick = async () => {
  const { data: { user } } = await c.auth.getUser();
  const { error } = await c.auth.resetPasswordForEmail(user.email, { redirectTo: V.redirect });
  say("pfMsg", error ? error.message : "Reset link sent to your email.", !error);
};
$("pfOut").onclick = () => { V.closeModal("profileModal"); $("logoutBtn").click(); };
$("pfDel").onclick = async () => {
  const password = $("pfPass").value;
  if (!password) return say("pfMsg", "Enter your password first.");
  if (!confirm("Delete your account permanently? This cannot be undone.")) return;
  const { data: { user } } = await c.auth.getUser();
  let { error } = await c.auth.signInWithPassword({ email: user.email, password });
  if (!error) ({ error } = await c.rpc("delete_my_account"));
  if (error) return say("pfMsg", error.message);
  await c.auth.signOut({ scope: "local" });
  V.closeModal("profileModal"); V.toast("Account deleted.");
};

$("goSignup").onclick = () => { V.closeModal("loginModal"); V.clearMessage("suMsg"); V.openModal("signupModal"); };
$("suName").oninput = e => {
  clearTimeout(timer);
  const n = e.target.value.trim();
  timer = setTimeout(async () => {
    if (n.length < 3) return;
    const { data, error } = await c.rpc("username_available", { n });
    if (!error && e.target.value.trim() === n) $("suHint").textContent = data ? "✓ Username available" : "✗ Taken or not allowed";
  }, 350);
};
$("suForm").onsubmit = async e => {
  e.preventDefault();
  const b = $("suBtn"), username = $("suName").value.trim();
  b.disabled = true; V.clearMessage("suMsg");
  try {
    const free = await c.rpc("username_available", { n: username });
    if (free.error) throw free.error;
    if (!free.data) throw new Error("That username is taken or not allowed.");
    const { data, error } = await c.auth.signUp({
      email: $("suEmail").value.trim(), password: $("suPass").value,
      options: { data: { username }, emailRedirectTo: V.redirect }
    });
    if (error) throw error;
    $("suPass").value = "";
    if (data.session) { V.closeModal("signupModal"); V.toast("Account created."); }
    else say("suMsg", "Check your email and open the verification link, then log in.", true);
  } catch (err) { say("suMsg", err.message); }
  finally { b.disabled = false; }
};

// Admin user list. The database enforces access; hiding the button is not the protection.
async function users() {
  const q = $("usQ").value.replace(/[^A-Za-z0-9_-]/g, "");
  let r = c.from("profiles").select("id,username,player_id,status", { count: "exact" })
    .order("created_at", { ascending: false }).limit(50);
  if (q) r = r.or(`username.ilike.%${q}%,player_id.ilike.%${q}%`);
  const { data, count, error } = await r;
  $("usStats").textContent = error ? error.message : `${count} account(s)`;
  $("usList").replaceChildren(...(data || []).map(u => {
    const row = document.createElement("div"), label = document.createElement("span"), b = document.createElement("button");
    const active = u.status === "active";
    row.className = "vrow";
    label.textContent = `${u.username} · ${u.player_id} · ${u.status}`;
    b.type = "button"; b.className = "btn small " + (active ? "danger" : "ghost");
    b.textContent = active ? "Suspend" : "Reactivate";
    b.onclick = async () => {
      const res = await c.rpc("admin_set_status", { target: u.id, new_status: active ? "suspended" : "active" });
      if (res.error) V.toast(res.error.message); else users();
    };
    row.append(label, b);
    return row;
  }));
}
$("usersBtn").onclick = () => { V.openModal("usersModal"); users(); };
$("usQ").oninput = () => { clearTimeout(timer); timer = setTimeout(users, 300); };

c.auth.onAuthStateChange((event, session) => {
  if (event === "PASSWORD_RECOVERY") V.openModal("resetModal");
  setTimeout(() => load(session), 0); // no Supabase calls inside this callback
});
const linkError = new URLSearchParams(location.hash.slice(1)).get("error_description");
if (linkError) V.toast(linkError);
})();
