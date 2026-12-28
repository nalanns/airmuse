const TOKEN = "airmuse-token";

export class ApiError extends Error {
  constructor(message, status) {
    super(message);
    this.status = status;
  }
}

function read(key) {
  try {
    return localStorage.getItem(key);
  } catch {
    return null;
  }
}

let token = read(TOKEN);

export const getToken = () => token;

export function setToken(value) {
  token = value;
  try {
    if (value) localStorage.setItem(TOKEN, value);
    else localStorage.removeItem(TOKEN);
  } catch {
    return;
  }
}

function messageFrom(data, status) {
  if (data && typeof data === "object") {
    const first = data.detail ?? Object.values(data)[0];
    const text = Array.isArray(first) ? first[0] : first;
    if (typeof text === "string") return text;
  }
  return `The server answered with an error (${status}).`;
}

async function request(method, path, body) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body) headers["Content-Type"] = "application/json";
  let response;
  try {
    response = await fetch(`/api/${path}`, { method, headers, body: body && JSON.stringify(body) });
  } catch {
    throw new ApiError("Cannot reach the server. Check the connection.", 0);
  }
  const data = response.status === 204 ? null : await response.json().catch(() => null);
  if (!response.ok) throw new ApiError(messageFrom(data, response.status), response.status);
  return data;
}

export const api = {
  get: path => request("GET", path),
  post: (path, body) => request("POST", path, body),
  put: (path, body) => request("PUT", path, body),
  delete: path => request("DELETE", path)
};
