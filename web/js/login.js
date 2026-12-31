import { api, getToken, setToken } from "./api.js";
import { $, show } from "./dom.js";

const GONE = [404, 409, 410];
const code = new URLSearchParams(location.search).get("code");
let creating = false;
let toastTimer = 0;

function toast(text) {
  $("toast").textContent = text;
  $("toast").hidden = false;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => { $("toast").hidden = true; }, 4000);
}

async function approve(button, username) {
  button.disabled = true;
  try {
    await api.post(`auth/qr/${encodeURIComponent(code)}/approve`);
    $("done-name").textContent = username;
    show("done");
    $("play-here").hidden = !(await fetch("tiles/index.html", { method: "HEAD" }).catch(() => ({}))).ok;
  } catch (error) {
    if (GONE.includes(error.status)) show("expired");
    else toast(error.message);
  } finally {
    button.disabled = false;
  }
}

function askAccount(create) {
  creating = create;
  $("account-title").textContent = create ? "Create an account" : "Sign in";
  $("account-submit").textContent = create ? "Create account" : "Sign in";
  $("account-switch").textContent = create ? "I already have an account" : "Create an account";
  $("password").autocomplete = create ? "new-password" : "current-password";
  show("account");
}

$("account-switch").onclick = () => askAccount(!creating);
$("account-form").onsubmit = async event => {
  event.preventDefault();
  $("account-submit").disabled = true;
  const data = { username: $("username").value.trim(), password: $("password").value };
  try {
    const session = await api.post(creating ? "auth/register" : "auth/login", data);
    $("password").value = "";
    setToken(session.token);
    await approve($("account-submit"), session.username);
  } catch (error) {
    toast(error.message);
  } finally {
    $("account-submit").disabled = false;
  }
};
$("approve").onclick = () => approve($("approve"), $("me").textContent);
$("other").onclick = () => askAccount(false);

async function begin() {
  if (!code) return show("expired");
  const user = getToken() ? await api.get("me").catch(() => null) : null;
  if (!user) return askAccount(false);
  $("me").textContent = user.username;
  return show("confirm");
}
begin();
