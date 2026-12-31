"use strict";

function input(key, title, value = "", mode = "text") {
  return `<label>${title}<input name="${key}" value="${esc(value)}" inputmode="${mode}"
      ${mode === "numeric" ? 'placeholder="0"' : ""} autocomplete="off" /></label>`;
}

function notify(message) {
  const toast = $("#toast");
  toast.hidden = false;
  toast.textContent = message;
  clearTimeout(notify.timer);
  notify.timer = setTimeout(() => {
    toast.hidden = true;
  }, 3300);
}

function modal(title, fields, submit, submitTitle = "保存") {
  const dialog = $("#dialog");
  const form = $("#form");
  form.innerHTML = `
    <div class="dialog-heading">
      <h2 id="dialog-title">${esc(title)}</h2>
      ${button("close", "关闭", 'id="cancel" class="quiet"')}
    </div>
    ${fields}
    <p class="error" id="error" role="alert" hidden></p>
    ${
      submit
        ? `<div class="dialog-footer"><button type="submit" class="primary">
      ${icon("check")}<span>${esc(submitTitle)}</span></button></div>`
        : ""
    }`;
  $("#cancel").onclick = () => {
    if (!locked) dialog.close();
  };
  form.oninput = null;
  form.onsubmit = async (event) => {
    event.preventDefault();
    if (locked || !submit) return;
    locked = true;
    const saveButton = form.querySelector('[type="submit"]');
    const error = $("#error");
    error.hidden = true;
    saveButton.disabled = true;
    try {
      const result = await submit(Object.fromEntries(new FormData(form)));
      if (result !== false) {
        dialog.close();
        notify("已保存");
      }
    } catch (err) {
      error.textContent = err.message;
      error.hidden = false;
      error.scrollIntoView({ block: "nearest" });
    } finally {
      locked = false;
      saveButton.disabled = false;
    }
  };
  for (const el of form.querySelectorAll('[inputmode="numeric"],[inputmode="decimal"]')) {
    el.addEventListener("focus", () => el.select());
    el.addEventListener("input", () => {
      const value = el.value.replace(/^0+(?=\d)/, "");
      if (el.value !== value) el.value = value;
    });
  }
  if (!dialog.open) dialog.showModal();
  dialog.scrollTop = 0;
  $("#cancel").focus();
}

async function readPhoto(file) {
  if (!file) return null;
  if (file.size > 25 * 1024 * 1024) throw Error("照片超过 25 MB，请选择较小的图片。");
  const url = URL.createObjectURL(file);
  try {
    const image = new Image();
    image.src = url;
    await image.decode();
    const ratio = Math.min(1, 560 / Math.max(image.width, image.height));
    const canvas = document.createElement("canvas");
    canvas.width = Math.max(1, Math.round(image.width * ratio));
    canvas.height = Math.max(1, Math.round(image.height * ratio));
    const ctx = canvas.getContext("2d");
    ctx.fillStyle = "#fff";
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.drawImage(image, 0, 0, canvas.width, canvas.height);
    const photo = canvas.toDataURL("image/jpeg", 0.8);
    if (!photoSource(photo)) throw Error("无法读取照片。");
    return photo;
  } catch {
    throw Error("无法读取照片，请试试 JPG 或 PNG 图片。");
  } finally {
    URL.revokeObjectURL(url);
  }
}

function editProduct(source, copy = false) {
  const editing = source && !copy;
  const initial = source ?? {};
  let photo = photoSource(initial.photo);
  let photoTask = Promise.resolve(photo);
  const photoFields = `
    <div class="photo-editor">
      <div id="photo-preview">${thumbnail({ photo })}</div>
      <div class="photo-actions">
        ${button("photo", "拍照", 'id="take-photo"')}
        ${button("plus", "选照片", 'id="pick-photo"')}
        ${button("close", "移除", 'id="remove-photo"')}
      </div>
      <input id="camera" type="file" accept="image/*" capture="environment" hidden />
      <input id="photo-file" type="file" accept="image/*" hidden />
    </div>`;
  modal(
    editing ? "编辑商品" : copy ? "复制商品规格" : "新增商品",
    photoFields +
      input("name", "品名", initial.name) +
      input("code", "款号", initial.code) +
      `<div class="filter-row">${input("color", "颜色", copy ? "" : initial.color)}
      ${input("size", "尺寸", copy ? "" : initial.size)}</div>` +
      `<label>分类<select name="category">${categories
        .map(
          (category) =>
            `<option ${category === initial.category ? "selected" : ""}>${category}</option>`,
        )
        .join("")}</select></label>` +
      input("supplier", "供货商（选填）", initial.supplier) +
      `<div class="filter-row">${input("price", "零售价（元）", source ? initial.price / 100 : "", "decimal")}
      ${input("buy", "参考进价（元）", source ? initial.buy / 100 : "", "decimal")}</div>` +
      (editing ? "" : input("n", "期初库存（件）", "", "numeric")) +
      input("threshold", "补货提醒（件）", initial.threshold ?? 2, "numeric"),
    async (form) => {
      const name = form.name.trim();
      const code = form.code.trim();
      const color = form.color.trim();
      const size = form.size.trim();
      if (!name || !code) throw Error("请填写品名和款号。");
      const fields = { name, code, color, size };
      if (
        book.products.some(
          (p) =>
            p.id !== (editing ? source.id : null) &&
            ["code", "color", "size"].every(
              (key) => p[key].trim().toLowerCase() === fields[key].toLowerCase(),
            ),
        )
      )
        throw Error("已存在相同款号、颜色和尺寸。请在库存里查找，或到「已停用」里恢复。");

      const product = {
        ...fields,
        id: editing ? source.id : id(),
        category: form.category,
        supplier: form.supplier.trim(),
        price: number(form.price, true),
        buy: number(form.buy, true),
        threshold: number(form.threshold),
        photo: (await photoTask) || null,
        archived: editing && Boolean(source.archived),
      };
      const next = structuredClone(book);
      if (editing) {
        const index = next.products.findIndex((p) => p.id === source.id);
        next.products[index] = product;
      } else {
        const count = number(form.n || "0");
        next.products.unshift(product);
        if (count)
          next.entries.unshift(
            entry(product, "进货", count, product.buy, count * product.buy, "期初库存"),
          );
      }
      await save(next);
    },
  );
  $("#take-photo").onclick = () => $("#camera").click();
  $("#pick-photo").onclick = () => $("#photo-file").click();
  $("#remove-photo").onclick = () => {
    photo = "";
    photoTask = Promise.resolve("");
    $("#photo-preview").innerHTML = thumbnail({});
  };
  for (const field of [$("#camera"), $("#photo-file")]) {
    field.onchange = () => {
      if (!field.files[0]) return;
      const task = readPhoto(field.files[0]);
      photoTask = task;
      task
        .then((result) => {
          if (photoTask !== task || !$("#photo-preview")) return;
          photo = result;
          $("#photo-preview").innerHTML = thumbnail({ photo });
        })
        .catch((error) => {
          if (photoTask !== task || !$("#photo-preview")) return;
          photoTask = Promise.resolve(photo);
          notify(error.message);
        });
      field.value = "";
    };
  }
}

function itemDetail(product) {
  const p = product;
  const s = stock(p.id);
  const actions = [
    button("edit", "编辑商品", `data-edit="${esc(p.id)}"`),
    button("duplicate", "复制规格", `data-copy="${esc(p.id)}"`),
  ];
  if (!p.archived) {
    for (const kind of ["销售", "进货", "盘点"]) {
      actions.unshift(
        button(
          kind,
          kind === "销售" ? "卖货" : kind,
          `data-product="${esc(p.id)}" data-kind="${kind}" ${kind === "销售" && s.n === 0 ? "disabled" : ""}`,
        ),
      );
    }
  }
  if (s.n === 0)
    actions.push(
      button(
        p.archived ? "restore" : "archive",
        p.archived ? "恢复使用" : "停用商品",
        `data-archive="${esc(p.id)}"`,
      ),
    );
  modal(
    p.name,
    `
    <div class="detail-product">${thumbnail(p)}<div><strong>${esc(label(p))}</strong>
      <p class="helper">${esc([p.category, p.supplier].filter(Boolean).join(" · "))}</p></div></div>
    <div class="metric-grid compact">
      ${stat("库存", s.n + " 件")}${stat("售价", money(p.price))}
      ${stat("参考进价", money(p.buy))}${stat("平均成本", money(s.n ? cost(s, 1) : 0))}
      ${stat("库存成本", money(s.v))}${stat("补货线", p.threshold + " 件")}
    </div>
    <div class="grid">${actions.join("")}</div>
    <h3>该规格流水</h3>${entryRows(book.entries.filter((e) => e.product === p.id))}`,
  );
}

function receipt(entry) {
  const original = entry.original && book.entries.find((e) => e.id === entry.original);
  const options = [];
  if (original)
    options.push(button("流水", "查看原销售单", `data-entry="${esc(original.id)}"`));
  if (!entry.void && entry.kind === "销售" && left(entry) > 0) {
    options.push(
      button("退货", `退货（可退 ${left(entry)} 件）`, `data-refund="${esc(entry.id)}"`),
    );
  }
  if (!entry.void && live().find((e) => e.product === entry.product)?.id === entry.id) {
    options.push(
      button("reset", "撤销这笔账", `class="danger" data-void="${esc(entry.id)}"`),
    );
  }
  modal(
    "流水详情",
    `
    <p><strong>${esc(entry.label)}</strong></p>
    <dl class="details-list">
      <div><dt>业务</dt><dd>${icon(entry.kind)} ${entry.kind}${entry.void ? " · 已撤销" : ""}</dd></div>
      <div><dt>时间</dt><dd>${esc(new Date(entry.date).toLocaleString("zh-CN"))}</dd></div>
      <div><dt>库存变化</dt><dd>${entry.delta} 件</dd></div>
      ${entry.kind === "盘点" ? "" : `<div><dt>单价</dt><dd>${money(entry.price)}</dd></div>`}
      ${["销售", "退货"].includes(entry.kind) ? `<div><dt>毛利</dt><dd>${money(profit(entry))}</dd></div>` : ""}
      ${entry.staff ? `<div><dt>经手人</dt><dd>${esc(entry.staff)}</dd></div>` : ""}
      ${entry.note ? `<div><dt>备注</dt><dd>${esc(entry.note)}</dd></div>` : ""}
    </dl><div class="grid">${options.join("")}</div>`,
  );
}

function move(product, kind, sale) {
  if (product.archived) throw Error("此商品已停用，请先在库存中恢复使用。");
  const startingBook = book;
  const current = stock(product.id);
  const unit = sale?.price ?? (kind === "销售" ? product.price : product.buy);
  const count = kind === "盘点";
  const max = count
    ? 99999
    : kind === "销售"
      ? current.n
      : Math.min(99999 - current.n, sale ? left(sale) : 99999);
  const min = count ? 0 : 1;
  if (max < min) throw Error("当前库存无法办理这项操作。");
  modal(
    kind + " · " + label(product),
    `
    <p class="helper">当前库存 ${current.n} 件${sale ? " · 可退 " + left(sale) + " 件" : ""}</p>
    <label for="quantity">${count ? "实际库存" : "数量"}</label>
    <div class="stepper">
      ${button("minus", "减少", 'id="quantity-minus"')}
      <input id="quantity" name="n" aria-label="数量" inputmode="numeric" value="${count ? current.n : 1}" />
      ${button("plus", "增加", 'id="quantity-plus"')}
    </div>` +
      (count
        ? ""
        : sale
          ? `<p>原单价 ${money(unit)}</p>`
          : input("price", "实际单价（元）", unit / 100, "decimal")) +
      input("note", count ? "盘点原因（必填）" : "备注（选填）") +
      '<p id="movement-preview" class="notice" aria-live="polite"></p>',
    async (form) => {
      if (startingBook !== book) throw Error("账本已变化，请重新打开。");
      const n = number(form.n);
      if (n < min || n > max) throw Error(`数量请填 ${min} 至 ${max} 件。`);
      const price = sale ? unit : count ? 0 : number(form.price, true);
      let delta;
      let value;
      if (kind === "销售") {
        delta = -n;
        value = -cost(current, n);
      } else if (sale) {
        delta = n;
        const returnedCost = live()
          .filter((e) => e.original === sale.id)
          .reduce((sum, e) => sum + e.value, 0);
        value = cost({ n: left(sale), v: -sale.value - returnedCost }, n);
      } else if (kind === "进货") {
        delta = n;
        value = n * price;
      } else {
        if (!form.note.trim() || n === current.n)
          throw Error("请调整实有数量并填写原因。");
        delta = n - current.n;
        value =
          delta < 0
            ? -cost(current, -delta)
            : delta * (current.n ? cost(current, 1) : product.buy);
      }
      const next = structuredClone(book);
      next.entries.unshift(
        entry(product, kind, delta, price, value, form.note.trim(), sale?.id),
      );
      if (kind === "进货") next.products.find((p) => p.id === product.id).buy = price;
      await save(next);
    },
    "确认" + kind,
  );

  const quantity = $("#quantity");
  const update = () => {
    const n = Number(quantity.value);
    const preview = $("#movement-preview");
    const valid = /^\d+$/.test(quantity.value) && n >= min && n <= max;
    const unitText = $("#form [name=price]")?.value;
    const price =
      unitText == null
        ? unit
        : /^\d{1,6}(\.\d{0,2})?$/.test(unitText)
          ? number(unitText, true)
          : null;
    $("#quantity-minus").disabled = n <= min;
    $("#quantity-plus").disabled = n >= max;
    if (!valid) {
      preview.textContent = `可填写 ${min} 至 ${max} 件`;
      return;
    }
    const after = count ? n : current.n + (kind === "销售" ? -n : n);
    const loss = kind === "销售" && price != null && n * price < cost(current, n);
    preview.textContent =
      `库存 ${current.n} → ${after} 件` +
      (!count && price != null ? ` · 金额 ${money(n * price)}` : "") +
      (loss ? ` · 低于成本，预计亏损 ${money(cost(current, n) - n * price)}` : "");
    preview.classList.toggle("warn", loss);
  };
  $("#quantity-minus").onclick = () => {
    quantity.value = String(
      Math.max(min, Math.min(max, (Number(quantity.value) || min) - 1)),
    );
    update();
  };
  $("#quantity-plus").onclick = () => {
    quantity.value = String(
      Math.max(min, Math.min(max, (Number(quantity.value) || 0) + 1)),
    );
    update();
  };
  $("#form").oninput = update;
  update();
}
