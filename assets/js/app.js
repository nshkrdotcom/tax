import { Socket } from "phoenix";
import { LiveSocket } from "phoenix_live_view";
import { mountWorkbench } from "./workbench.mjs";
import { mountAtlas } from "./atlas/entry.mjs";
import "../css/app.css";

const Hooks = {
  TaxAtlas: {
    mounted() {
      this.atlas = mountAtlas(this.el, (payload, callback) => this.pushEvent("atlas", payload, callback), false,
        (url, replace) => {
          // Use the normal LiveView patch entry point: the server owns route
          // and mode validation, including history traversal and replay pins.
          const anchor = document.createElement("a");
          anchor.href = url;
          anchor.dataset.phxLink = "patch";
          anchor.dataset.phxLinkState = replace ? "replace" : "push";
          anchor.hidden = true;
          this.el.appendChild(anchor);
          anchor.click();
          anchor.remove();
        });
      this.atlas.setConnected(false);
      this.atlas.update(JSON.parse(this.el.dataset.state));
      this.atlasConnected = true;
      this.atlasGeneration = 0;
      this.handleEvent("atlas:state", payload => {
        if (!this.atlasConnected || this.atlasRefreshing) return;
        this.atlas.update(payload);
        this.atlasWatch();
      });
      this.atlasRefresh();
    },
    atlasWatch() {
      if (!this.atlasConnected || this.atlasRefreshing) return;
      clearTimeout(this.atlasTimer);
      const generation = ++this.atlasGeneration;
      this.pushEvent("atlas", {action: "watch"}, result => {
        if (generation !== this.atlasGeneration) return;
        if (!result?.ok) {
          clearTimeout(this.atlasTimer);
          this.atlasTimer = setTimeout(() => this.atlasRefresh(), 1000);
        }
      });
      // The sampler may restart while it holds a credit. Reconcile by a
      // read-only refresh, not by resending a command or queuing more frames.
      this.atlasTimer = setTimeout(() => this.atlasRefresh(), 6000);
    },
    atlasRefresh() {
      if (!this.atlasConnected || this.atlasRefreshing) return;
      clearTimeout(this.atlasTimer);
      const generation = ++this.atlasGeneration;
      this.atlasRefreshing = true;
      this.atlas.setConnected(false);
      this.pushEvent("atlas", {action: "refresh"}, payload => {
        if (!this.atlasConnected || generation !== this.atlasGeneration) return;
        this.atlasRefreshing = false;
        this.atlas.update(payload, {refresh: true});
        this.atlas.setConnected(true);
        this.atlasWatch();
      });
    },
    disconnected() {
      this.atlasConnected = false;
      this.atlasRefreshing = false;
      this.atlasGeneration++;
      clearTimeout(this.atlasTimer);
      this.atlas?.setConnected(false);
    },
    reconnected() {
      this.atlasConnected = true;
      this.atlasRefresh();
    },
    destroyed() {
      this.atlasConnected = false;
      this.atlasGeneration++;
      clearTimeout(this.atlasTimer);
      this.atlas?.destroy();
    }
  },
  TaxWorkbench: {
    mounted() {
      this.workbench = mountWorkbench(this.el, payload => this.pushEvent("tax", payload));
      this.handleEvent("tax:state", payload => this.workbench.update(payload));
      this.workbench.update(JSON.parse(this.el.dataset.state));
    },
    disconnected() { this.workbench?.setConnected(false); },
    reconnected() {
      this.workbench?.setConnected(true);
      const workbench = this.workbench;
      this.pushEvent("tax", {action: "refresh"}, payload => workbench?.reconcile(payload));
    },
    destroyed() { this.workbench?.destroy(); }
  }
};
const csrfToken = document.querySelector("meta[name='csrf-token']").content;
const liveSocket = new LiveSocket("/live", Socket, {params: {_csrf_token: csrfToken}, hooks: Hooks});
liveSocket.connect();
