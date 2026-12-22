<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Employee Management System</title>
<style>
  body { font-family: system-ui, sans-serif; max-width: 860px; margin: 2rem auto; padding: 0 1rem; }
  h1 { margin-bottom: .25rem; }
  form { display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: .5rem; margin: 1rem 0; }
  input, button { padding: .5rem; font-size: 1rem; }
  table { border-collapse: collapse; width: 100%; }
  th, td { border-bottom: 1px solid #ddd; padding: .5rem; text-align: left; }
  #msg { min-height: 1.5rem; color: #b00020; }
[hidden] { display: none !important; }</style>
</head>
<body>
<h1>Employee Management System</h1>
<p>Serverless: CloudFront &rarr; API Gateway &rarr; Lambda &rarr; DynamoDB (deployed with Terraform)</p>

<p><button id="register">Register</button> <button id="signin">Sign in</button> <button id="signout">Sign out</button></p>

<div id="me" hidden><p id="whoami"></p><p>Resume (PDF): <input type="file" id="resume" accept="application/pdf"> <button type="button" id="upload">Upload</button></p></div><div id="leave" hidden><h3>Leave</h3>
<p>From <input type="date" id="lfrom"> To <input type="date" id="lto"> <input id="lreason" placeholder="Reason"> <button type="button" id="lapply">Apply</button></p>
<div id="llist"></div></div>
<form id="form" hidden>
  <input id="empId" placeholder="Employee ID" required>
  <input id="name" placeholder="Name" required>
  <input id="department" placeholder="Department">
  <input id="role" placeholder="Role">
  <button type="submit">Add</button>
  <button type="button" id="update">Update</button>
</form>
<div id="msg"></div>

<table id="list" hidden>
  <thead><tr><th>ID</th><th>Name</th><th>Department</th><th>Role</th><th></th></tr></thead>
  <tbody id="rows"></tbody>
</table>

<div id="audit" hidden><h3>Audit log</h3><div id="alist"></div></div>
<div id="profile" hidden><h3>My profile</h3>
<p><input id="pname" placeholder="Name"> <input id="pdept" placeholder="Department"> <button type="button" id="psave">Save profile</button></p></div>
<div id="report" hidden><h3>Dashboard report</h3><div id="rbox" style="white-space:pre-line"></div></div>
<div id="users" hidden><h3>User management</h3><div id="ulist"></div></div>
<script>
async function loadUsers(me) {
  document.getElementById("users").hidden = !isAdmin;
  if (!isAdmin) { return; }
  var box = document.getElementById("ulist");
  var list = await call("GET", "/users");
  box.textContent = "";
  list.forEach(function (u) {
    var row = document.createElement("p");
    row.textContent = u.email + " | " + (u.roles.join(", ") || "Employee (default)") + " ";
    if (u.username !== me.empId) {
      var pick = document.createElement("select");
      ["Employee", "Manager", "Admin"].forEach(function (r) { pick.add(new Option(r, r)); });
      pick.value = u.roles[0] || "Employee";
      var save = document.createElement("button");
      save.textContent = "Change role";
      save.onclick = function () { run(function () { return call("PUT", "/users/" + u.username + "/role", { role: pick.value }); }); };
      row.appendChild(pick);
      row.appendChild(save);
    }
    box.appendChild(row);
  });
}

async function loadReport(me) {
  var p = me.profile || {};
  document.getElementById("pname").value = p.name || "";
  document.getElementById("pdept").value = p.department || "";
  document.getElementById("profile").hidden = false;
  var boss = me.roles.indexOf("Admin") >= 0 || me.roles.indexOf("Manager") >= 0;
  document.getElementById("report").hidden = !boss;
  if (!boss) { return; }
  var r = await call("GET", "/report");
  var lines = ["Employees: " + r.employees, "Resumes uploaded: " + r.resumes,
    "Leave: " + r.leaves.Pending + " pending, " + r.leaves.Approved + " approved, " + r.leaves.Rejected + " rejected"];
  Object.keys(r.departments).forEach(function (d) { lines.push(d + ": " + r.departments[d]); });
  document.getElementById("rbox").textContent = lines.join(String.fromCharCode(10));
}
document.addEventListener("click", function (ev) {
  if (ev.target.id !== "psave") { return; }
  run(function () { return call("PUT", "/me", { name: val("pname"), department: val("pdept") }); });
});

async function loadAudit() {
  document.getElementById("audit").hidden = !isAdmin;
  if (!isAdmin) { return; }
  var box = document.getElementById("alist");
  var list = await call("GET", "/audit");
  box.textContent = list.length ? "" : "No activity yet.";
  list.forEach(function (x) {
    var row = document.createElement("p");
    row.textContent = x.time + " | " + x.who + " | " + x.action + " | " + x.target;
    box.appendChild(row);
  });
}

var API = "${api_url}";
var AUTH = "https://${cognito_domain}";
var CLIENT = "${client_id}";
var HOME = location.origin + "/";

function b64(bytes) {
  return btoa(String.fromCharCode.apply(null, bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
async function signIn(path) {
  var verifier = b64(crypto.getRandomValues(new Uint8Array(32)));
  sessionStorage.setItem("verifier", verifier);
  var hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier));
  location.href = AUTH + (path === "/signup" ? "/signup?" : "/oauth2/authorize?") + new URLSearchParams({
    response_type: "code", client_id: CLIENT, redirect_uri: HOME, scope: "openid email profile",
    code_challenge_method: "S256", code_challenge: b64(new Uint8Array(hash)) });
}
async function finishSignIn() {
  var code = new URLSearchParams(location.search).get("code");
  if (!code) { return; }
  var res = await fetch(AUTH + "/oauth2/token", { method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "authorization_code", client_id: CLIENT, code: code,
      redirect_uri: HOME, code_verifier: sessionStorage.getItem("verifier") || "" }) });
  if (res.ok) { sessionStorage.setItem("token", (await res.json()).id_token); }
  history.replaceState(null, "", HOME);
}
var isAdmin = false; var msg = document.getElementById("msg");

function val(id) { return document.getElementById(id).value.trim(); }
function payload() {
  return { empId: val("empId"), name: val("name"), department: val("department"), role: val("role") };
}

async function call(method, path, body) {
  var token = sessionStorage.getItem("token");
  if (!token) { throw new Error("Please sign in."); }
  var res = await fetch(API + path, {
    method: method,
    headers: { "Content-Type": "application/json", "Authorization": "Bearer " + token },
    body: body ? JSON.stringify(body) : undefined
  });
  var data = await res.json().catch(function () { return {}; });
  if (res.status === 401) { sessionStorage.removeItem("token"); throw new Error("Please sign in."); }
  if (!res.ok) { throw new Error(data.error || ("HTTP " + res.status)); }
  return data;
}

async function load() {
  var tbody = document.getElementById("rows");
  tbody.textContent = "";
  var list = await call("GET", "/employees");
  list.forEach(function (e) {
    var tr = document.createElement("tr");
    ["empId", "name", "department", "role"].forEach(function (k) {
      var td = document.createElement("td");
      td.textContent = e[k] || "";
      tr.appendChild(td);
    });
    var td = document.createElement("td");
    var b = document.createElement("button");
    b.textContent = "Delete";
    b.onclick = function () { run(function () { return call("DELETE", "/employees/" + encodeURIComponent(e.empId)); }); };
    if (isAdmin) { td.appendChild(b); }
    tr.appendChild(td);
    tbody.appendChild(tr);
  });
}

async function refresh() {
  if (!sessionStorage.getItem("token")) { return; }
  var me = await call("GET", "/me");
  isAdmin = me.roles.indexOf("Admin") >= 0;
  var canList = isAdmin || me.roles.indexOf("Manager") >= 0;
  var cv = me.profile && me.profile.resumeKey ? "uploaded" : "not uploaded";
  document.getElementById("whoami").textContent = "Role: " + me.roles.join(", ") + " | Resume: " + cv;
  document.getElementById("me").hidden = false;
  await loadLeaves(me);
  await loadAudit();
  await loadReport(me);
  await loadUsers(me);
  document.getElementById("form").hidden = !isAdmin;
  document.getElementById("list").hidden = !canList;
  if (canList) { await load(); }
}
async function loadLeaves(me) {
  var box = document.getElementById("llist");
  var boss = me.roles.indexOf("Admin") >= 0 || me.roles.indexOf("Manager") >= 0;
  var list = await call("GET", "/leaves");
  box.textContent = list.length ? "" : "No leave requests.";
  list.forEach(function (l) {
    var row = document.createElement("p");
    row.textContent = l.email + " | " + l.from + " to " + l.to + " | " + l.reason + " | " + l.status + " ";
    if (boss && l.status === "Pending" && l.empId !== me.empId) {
      ["Approved", "Rejected"].forEach(function (s) {
        var b = document.createElement("button");
        b.textContent = s === "Approved" ? "Approve" : "Reject";
        b.onclick = function () { run(function () { return call("PUT", "/leaves/" + l.empId + "/" + l.leaveId, { status: s }); }); };
        row.appendChild(b);
      });
    }
    box.appendChild(row);
  });
  document.getElementById("leave").hidden = false;
}
document.addEventListener("click", function (ev) {
  if (ev.target.id !== "lapply") { return; }
  run(function () { return call("POST", "/leaves", { from: val("lfrom"), to: val("lto"), reason: val("lreason") }); });
});
async function run(fn) {
  msg.textContent = "";
  try { await fn(); await refresh(); } catch (err) { msg.textContent = err.message; }
}

document.getElementById("form").addEventListener("submit", function (ev) {
  ev.preventDefault();
  run(function () { return call("POST", "/employees", payload()); });
});
document.getElementById("update").addEventListener("click", function () {
  var p = payload();
  if (!p.empId) { msg.textContent = "Enter the Employee ID to update."; return; }
  run(function () { return call("PUT", "/employees/" + encodeURIComponent(p.empId), p); });
});

document.getElementById("signin").addEventListener("click", signIn);
document.getElementById("signout").addEventListener("click", function () {
  sessionStorage.clear();
  location.href = AUTH + "/logout?" + new URLSearchParams({ client_id: CLIENT, logout_uri: HOME });
});

document.getElementById("upload").addEventListener("click", function () {
  run(async function () {
    var f = document.getElementById("resume").files[0];
    if (!f || f.type !== "application/pdf") { throw new Error("Choose a PDF file."); }
    var r = await call("POST", "/me/resume-url");
    var res = await fetch(r.uploadUrl, { method: "PUT", headers: { "Content-Type": "application/pdf" }, body: f });
    if (!res.ok) { throw new Error("Upload failed: " + res.status); }
  });
});
document.getElementById("register").onclick = function () { signIn("/signup"); };
run(finishSignIn);
</script>
</body>
</html>
