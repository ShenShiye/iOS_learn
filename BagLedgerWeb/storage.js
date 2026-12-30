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

async function restore(e) {
  try {
    const f = e.target.files[0];
    if (!f) return;
    if (f.size > 20000000) throw Error("备份不能超过 20 MB。");
    let data = JSON.parse(await f.text());
    if (data.format !== "bag-ledger-web-1") throw Error("请选择箱包小账网页版备份。");
    validate(data.book);
    if (confirm("恢复会替换当前账本。已备份现有数据并确认继续？")) await save(data.book);
  } catch (e) {
    alert(e.message);
  }
}
