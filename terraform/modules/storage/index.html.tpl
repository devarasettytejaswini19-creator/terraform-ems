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
</style>
</head>
<body>
<h1>Employee Management System</h1>
<p>Serverless: CloudFront &rarr; API Gateway &rarr; Lambda &rarr; DynamoDB (deployed with Terraform)</p>

<p><button id="signin">Sign in</button> <button id="signout">Sign out</button></p>

<form id="form">
  <input id="empId" placeholder="Employee ID" required>
  <input id="name" placeholder="Name" required>
  <input id="department" placeholder="Department">
  <input id="role" placeholder="Role">
  <button type="submit">Add</button>
  <button type="button" id="update">Update</button>
</form>
<div id="msg"></div>

<table>
  <thead><tr><th>ID</th><th>Name</th><th>Department</th><th>Role</th><th></th></tr></thead>
  <tbody id="rows"></tbody>
</table>

<script>
var API = "${api_url}";
var AUTH = "https://${cognito_domain}";
var CLIENT = "${client_id}";
var HOME = location.origin + "/";

function b64(bytes) {
  return btoa(String.fromCharCode.apply(null, bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
async function signIn() {
  var verifier = b64(crypto.getRandomValues(new Uint8Array(32)));
  sessionStorage.setItem("verifier", verifier);
  var hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(verifier));
  location.href = AUTH + "/oauth2/authorize?" + new URLSearchParams({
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
  if (res.ok) { sessionStorage.setItem("token", (await res.json()).access_token); }
  history.replaceState(null, "", HOME);
}
var msg = document.getElementById("msg");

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
    td.appendChild(b);
    tr.appendChild(td);
    tbody.appendChild(tr);
  });
}

async function run(fn) {
  msg.textContent = "";
  try { await fn(); await load(); } catch (err) { msg.textContent = err.message; }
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

run(finishSignIn);
</script>
</body>
</html>
