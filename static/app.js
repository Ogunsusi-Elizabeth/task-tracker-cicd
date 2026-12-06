const form = document.querySelector("#task-form");
const input = document.querySelector("#task-title");
const list = document.querySelector("#task-list");
const emptyState = document.querySelector("#empty-state");
const count = document.querySelector("#task-count");
const message = document.querySelector("#message");

async function request(url, options = {}) {
  const response = await fetch(url, {
    headers: { "Content-Type": "application/json" },
    ...options,
  });
  if (!response.ok) {
    const result = await response.json().catch(() => ({}));
    throw new Error(result.error || "Something went wrong. Please try again.");
  }
  return response.status === 204 ? null : response.json();
}

function renderTask(task) {
  const item = document.createElement("li");
  item.className = `task${task.completed ? " is-complete" : ""}`;

  const label = document.createElement("label");
  label.className = "task-label";
  const checkbox = document.createElement("input");
  checkbox.type = "checkbox";
  checkbox.checked = task.completed;
  checkbox.setAttribute("aria-label", `Mark ${task.title} ${task.completed ? "incomplete" : "complete"}`);
  checkbox.addEventListener("change", async () => {
    try {
      await request(`/api/tasks/${task.id}`, {
        method: "PATCH",
        body: JSON.stringify({ completed: checkbox.checked }),
      });
      await loadTasks();
    } catch (error) {
      checkbox.checked = !checkbox.checked;
      showMessage(error.message);
    }
  });

  const title = document.createElement("span");
  title.textContent = task.title;
  label.append(checkbox, title);

  const remove = document.createElement("button");
  remove.className = "delete-button";
  remove.type = "button";
  remove.textContent = "Delete";
  remove.setAttribute("aria-label", `Delete ${task.title}`);
  remove.addEventListener("click", async () => {
    try {
      await request(`/api/tasks/${task.id}`, { method: "DELETE" });
      await loadTasks();
    } catch (error) {
      showMessage(error.message);
    }
  });

  item.append(label, remove);
  return item;
}

function showMessage(text = "") {
  message.textContent = text;
}

async function loadTasks() {
  const tasks = await request("/api/tasks");
  list.replaceChildren(...tasks.map(renderTask));
  emptyState.hidden = tasks.length > 0;
  count.textContent = `${tasks.length} ${tasks.length === 1 ? "task" : "tasks"}`;
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  showMessage();
  try {
    await request("/api/tasks", {
      method: "POST",
      body: JSON.stringify({ title: input.value }),
    });
    input.value = "";
    await loadTasks();
    input.focus();
  } catch (error) {
    showMessage(error.message);
  }
});

loadTasks().catch((error) => showMessage(error.message));
