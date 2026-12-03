// When Front Door serves both the static site and /api routes, same-origin is used.
const API_BASE = window.API_BASE_URL || "";

const button = document.getElementById("load-data");
const status = document.getElementById("status");
const message = document.getElementById("message");
const output = document.getElementById("output");

button.addEventListener("click", async () => {
  button.disabled = true;
  status.textContent = "Connecting…";
  message.textContent = "Requesting /api/data";
  try {
    const response = await fetch(`${API_BASE}/api/data`, {
      method: "GET",
      headers: { "Accept": "application/json" }
    });
    if (!response.ok) throw new Error(`API returned HTTP ${response.status}`);
    const data = await response.json();
    status.textContent = "Connected";
    message.textContent = data.message || "API request succeeded.";
    output.textContent = JSON.stringify(data, null, 2);
  } catch (error) {
    status.textContent = "Connection failed";
    message.textContent = "Could not reach the API. Confirm Front Door routing and the VM origin configuration.";
    output.textContent = error.message;
  } finally {
    button.disabled = false;
  }
});
