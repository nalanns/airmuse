import qrcode from "../vendor/qrcode.mjs";

export function drawQr(holder, text) {
  const code = qrcode(0, "M");
  code.addData(text);
  code.make();
  holder.innerHTML = code.createSvgTag({ cellSize: 4, margin: 0, scalable: true });
}
