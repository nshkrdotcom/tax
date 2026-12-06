import { Socket } from "phoenix";
import { LiveSocket } from "phoenix_live_view";
import { mountWorkbench } from "./workbench.mjs";
import { mountAtlas } from "./atlas/entry.mjs";
import "../css/app.css";

const Hooks = {
  TaxAtlas: {
    mounted() {
      this.atlas = mountAtlas(this.el, (payload, callback) => this.pushEvent("atlas", payload, callback));
      this.handleEvent("atlas:state", payload => this.atlas.update(payload));
      this.atlas.update(JSON.parse(this.el.dataset.state));
    },
    disconnected() { this.atlas?.setConnected(false); },
    reconnected() {
      this.atlas?.setConnected(false);
      this.pushEvent("atlas", {action: "refresh"}, payload => {
        this.atlas?.update(payload);
        this.atlas?.setConnected(true);
      });
    },
    destroyed() { this.atlas?.destroy(); }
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
