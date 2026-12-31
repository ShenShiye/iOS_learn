"use strict";

// IndexedDB 持久化、备份导出与恢复。写入时核对版本，避免多窗口覆盖。

function request(r) {
  return new Promise((yes, no) => {
    r.onsuccess = () => yes(r.result);
    r.onerror = () => no(r.error);
  });
}

async function save(next) {
  if (demo) {
    book = next;
    render();
    return;
  }
  if (!ready) throw Error("账本尚未加载。");
  if (JSON.stringify(next).length > 36_000_000)
    throw Error("账本太大，请备份后减少照片再试。");
  const t = db.transaction("data", "readwrite"),
    s = t.objectStore("data");
  return new Promise((yes, no) => {
    let conflict = false;
    const r = s.get("ledger");
    r.onsuccess = () => {
      if ((r.result?.revision ?? 0) !== revision) {
        conflict = true;
        t.abort();
        return;
      }
      s.put({ revision: revision + 1, book: next }, "ledger");
    };
    t.oncomplete = () => {
      revision++;
      real = next;
      book = real;
      render();
      yes();
    };
    t.onabort = t.onerror = () =>
      no(
        Error(
          conflict
            ? "另一窗口已记账，请刷新页面后重试。"
            : "保存失败，请检查设备存储空间。",
        ),
      );
  });
}

function download(name, text, type) {
  const url = URL.createObjectURL(new Blob([text], { type })),
    a = document.createElement("a");
  a.href = url;
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 60000);
}

function importBook(data) {
  if (data?.format === "bag-ledger-web-1") return validate(data.book);
  if (!Array.isArray(data?.products) || !Array.isArray(data?.entries))
    throw Error("请选择箱包小账的 JSON 备份。");

  // Foundation's default JSONEncoder stores dates in seconds since 2001.
  const epoch = Date.UTC(2001, 0, 1);
  return validate({
    products: data.products.map(({ image, ...product }) => ({
      ...product,
      photo: image ? "data:image/jpeg;base64," + image : null,
    })),
    entries: data.entries.map(({ valueChange, date, voidBy, voidDate, ...entry }) => {
      if (typeof date !== "number" || typeof valueChange !== "number")
        throw Error("无法识别原生版流水。");
      return {
        ...entry,
        value: valueChange,
        date: new Date(epoch + date * 1000).toISOString(),
        void: voidBy != null,
        voidBy,
        voidDate:
          voidDate == null ? null : new Date(epoch + voidDate * 1000).toISOString(),
      };
    }),
  });
}

async function restore(e) {
  if (locked) return;
  locked = true;
  try {
    const f = e.target.files[0];
    if (!f) return;
    if (f.size > 50_000_000) throw Error("备份不能超过 50 MB。");
    const next = importBook(JSON.parse(await f.text()));
    if (
      confirm(
        `恢复 ${next.products.length} 个规格和 ${next.entries.length} 笔流水？这会替换当前账本。`,
      )
    ) {
      await save(next);
      notify("备份已恢复");
    }
  } catch (e) {
    alert(e.message);
  } finally {
    e.target.value = "";
    locked = false;
  }
}

function exportCsv(entries) {
  const cell = (value) => {
    const safe =
      typeof value === "string" ? value.replace(/^[\s]*[=+@-]/, "'$&") : String(value);
    return '"' + safe.replaceAll('"', '""') + '"';
  };
  const rows = entries
    ? [
        ["日期", "业务", "商品", "数量变化", "单价", "经手人", "备注", "状态"],
        ...book.entries.map((e) => [
          new Date(e.date).toLocaleString("zh-CN"),
          e.kind,
          e.label,
          e.delta,
          e.price / 100,
          e.staff ?? "",
          e.note,
          e.void ? "已撤销" : "有效",
        ]),
      ]
    : [
        [
          "品名",
          "款号",
          "颜色",
          "尺寸",
          "分类",
          "供货商",
          "库存",
          "售价",
          "库存成本",
          "状态",
        ],
        ...book.products.map((p) => [
          p.name,
          p.code,
          p.color,
          p.size,
          p.category ?? "",
          p.supplier ?? "",
          stock(p.id).n,
          p.price / 100,
          stock(p.id).v / 100,
          p.archived ? "已停用" : "在售",
        ]),
      ];
  download(
    entries ? "流水.csv" : "库存.csv",
    "\ufeff" + rows.map((row) => row.map(cell).join(",")).join("\r\n"),
    "text/csv",
  );
}
