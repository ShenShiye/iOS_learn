"use strict";

// 新增商品、进销存表单及输入校验。

const input = (key, title, value = "", decimal = false) =>
  `<label>${title}<input name="${key}" value="${esc(value)}" ${decimal ? 'inputmode="decimal"' : key === "n" || key === "threshold" ? 'inputmode="numeric"' : ""} ${key === "n" ? 'placeholder="0"' : ""}></label>`;

function modal(title, fields, submit) {
  $("#form").innerHTML =
    `<h2>${esc(title)}</h2>${fields}<p class="error" id="error" role="alert"></p><div class="grid"><button type="button" id="cancel">取消</button><button class="primary">确认保存</button></div>`;
  $("#cancel").onclick = () => $("#dialog").close();
  $("#form").onsubmit = async (e) => {
    e.preventDefault();
    if (locked) return;
    locked = true;
    try {
      await submit(Object.fromEntries(new FormData(e.target)));
      $("#dialog").close();
    } catch (e) {
      $("#error").textContent = e.message;
    } finally {
      locked = false;
    }
  };
  $("#form")
    .querySelectorAll("[inputmode]")
    .forEach((el) => {
      el.addEventListener("focus", () => el.select());
      el.oninput = () => {
        el.value = el.value.replace(/^0+(?=\d)/, "");
      };
    });
  $("#dialog").showModal();
}

function add() {
  modal(
    "新增商品",
    input("name", "品名") +
      input("code", "款号") +
      input("color", "颜色") +
      input("size", "尺寸") +
      input("price", "售价（元）", "", true) +
      input("buy", "进价（元）", "", true) +
      input("n", "期初库存") +
      input("threshold", "补货提醒", "2"),
    async (f) => {
      if (!f.name.trim() || !f.code.trim()) throw Error("请填写品名和款号。");
      if (
        book.products.some((p) =>
          ["code", "color", "size"].every(
            (k) => p[k].toLowerCase() === f[k].trim().toLowerCase(),
          ),
        )
      )
        throw Error("此款号、颜色和尺寸已经存在。");
      let p = {
          id: id(),
          name: f.name.trim(),
          code: f.code.trim(),
          color: f.color.trim(),
          size: f.size.trim(),
          price: number(f.price, true),
          buy: number(f.buy, true),
          threshold: number(f.threshold),
        },
        n = number(f.n || "0"),
        next = structuredClone(book);
      next.products.unshift(p);
      if (n) next.entries.unshift(entry(p, "进货", n, p.buy, n * p.buy, "期初库存"));
      await save(next);
    },
  );
}

function move(p, kind, sale) {
  const snapshot = JSON.stringify(book),
    s = stock(p.id),
    unit = sale?.price ?? (kind === "销售" ? p.price : p.buy);
  modal(
    kind + " · " + label(p),
    `<p>当前库存 <b>${s.n} 件</b>${sale ? " · 可退 " + left(sale) + " 件" : ""}</p>` +
      input("n", kind === "盘点" ? "实际库存" : "数量", kind === "盘点" ? s.n : "1") +
      (kind === "盘点"
        ? ""
        : sale
          ? `<p>原单价 ${money(unit)}</p>`
          : input("price", "实际单价（元）", unit / 100, true)) +
      input("note", kind === "盘点" ? "盘点原因（必填）" : "备注"),
    async (f) => {
      if (snapshot !== JSON.stringify(book)) throw Error("账本已变化，请重新打开。");
      const n = number(f.n),
        price = sale ? unit : kind === "盘点" ? 0 : number(f.price, true);
      let delta, value;
      if (kind === "销售") {
        if (!n || n > s.n) throw Error("请检查数量，库存不足。");
        delta = -n;
        value = -cost(s, n);
      } else if (kind === "退货") {
        if (!n || n > left(sale)) throw Error("超出可退数量。");
        delta = n;
        const used = live()
          .filter((e) => e.original === sale.id)
          .reduce((s, e) => s + e.value, 0);
        value = cost({ n: left(sale), v: -sale.value - used }, n);
      } else if (kind === "进货") {
        if (!n) throw Error("进货至少一件。");
        delta = n;
        value = n * price;
      } else {
        if (!f.note.trim() || n === s.n) throw Error("请调整实有数量并填写原因。");
        delta = n - s.n;
        value =
          delta < 0 ? -cost(s, -delta) : delta * (s.n ? Math.round(s.v / s.n) : p.buy);
      }
      if (s.n + delta > 99999) throw Error("库存不能超过 99999 件。");
      if (
        !confirm(
          `${kind} ${n} 件\n${kind === "盘点" ? "" : money(n * price) + "\n"}库存 ${s.n} → ${s.n + delta} 件，确认？`,
        )
      )
        return;
      const next = structuredClone(book);
      next.entries.unshift(entry(p, kind, delta, price, value, f.note.trim(), sale?.id));
      if (kind === "进货") next.products.find((x) => x.id === p.id).buy = price;
      await save(next);
    },
  );
}
