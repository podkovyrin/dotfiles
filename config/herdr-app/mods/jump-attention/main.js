import { View, div } from "gpui-kit";
import { agents, checking, closeOverlay, props, run } from "herdr";

const NEEDS_ATTENTION = new Set(["blocked", "done"]);

export default class JumpAttention extends View {
  init() {
    if (checking()) return;
    const target = agents()
      .filter((a) => NEEDS_ATTENTION.has(a.status) && !a.focused)
      .sort((a, b) => b.seq - a.seq)[0];
    closeOverlay(props().overlay);
    if (target) run("agent.focus", { terminal: target.address });
  }

  render() {
    return div();
  }
}
