"use strict";

function totals(entries) {
  return entries.reduce(
    (total, e) => {
      total.net += net(e);
      total.profit += profit(e);
      if (e.kind === "进货") total.purchases += e.delta * e.price;
      if (e.kind === "退货") total.refunds -= net(e);
      if (e.kind === "销售" || e.kind === "退货") total.units -= e.delta;
      return total;
    },
    { net: 0, profit: 0, purchases: 0, refunds: 0, units: 0 },
  );
}

function inventoryTotals() {
  let units = 0;
  let value = 0;
  for (const stock of stocks().values()) {
    units += stock.n;
    value += stock.v;
  }
  return { units, value };
}

function getReport() {
  const now = new Date();
  const end = new Date(now.getFullYear(), now.getMonth(), now.getDate());
  const start = new Date(end);
  if (reportPeriod === "week") start.setDate(start.getDate() - 6);
  if (reportPeriod === "recent") start.setDate(start.getDate() - 29);
  if (reportPeriod === "month") start.setDate(1);
  if (reportPeriod === "date" && reportDate) {
    start.setTime(new Date(reportDate + "T00:00:00").getTime());
    end.setTime(start.getTime());
  }

  const monthly = reportPeriod === "all";
  const periods = new Map();
  if (monthly) {
    for (let offset = 11; offset >= 0; offset--) {
      const date = new Date(now.getFullYear(), now.getMonth() - offset, 1);
      periods.set(dayKey(date).slice(0, 7), []);
    }
  } else {
    for (const date = new Date(start); date <= end; date.setDate(date.getDate() + 1)) {
      periods.set(dayKey(date), []);
    }
  }
  const entries = live().filter((entry) => {
    const key = dayKey(new Date(entry.date));
    const period = periods.get(monthly ? key.slice(0, 7) : key);
    if (period) period.push(entry);
    return monthly || Boolean(period);
  });

  const ranking = new Map();
  for (const entry of entries) {
    if (entry.kind !== "销售" && entry.kind !== "退货") continue;
    const row = ranking.get(entry.product) ?? { name: entry.label, units: 0 };
    row.units -= entry.delta;
    ranking.set(entry.product, row);
  }
  return {
    entries,
    series: [...periods].map(([key, period]) => ({ key, ...totals(period) })),
    monthly,
    ranking: [...ranking.values()].sort((a, b) => b.units - a.units),
  };
}

function stat(label, value) {
  return `<div class="stat"><span>${label}</span><strong>${value}</strong></div>`;
}

function chart(series, key, title, monthly) {
  const values = series.map((day) => day[key]);
  const high = Math.max(0, ...values);
  const low = Math.min(0, ...values);
  const span = high - low || 1;
  const baseline = high ? (high / span) * 100 : low ? 0 : 100;
  const day = series.find((day) => day.key === selectedDay);
  const formatDay = (key) =>
    monthly ? key.replace("-", "/") : key.slice(5).replace("-", "/");
  const interval = monthly ? "月" : "日";
  return `
    <section class="card chart-card">
      <h3>${icon("报表")} ${title}</h3>
      <p class="chart-detail">${day ? `${formatDay(day.key)} · <strong>${money(day[key])}</strong>` : `点柱子查看当${interval === "日" ? "天" : "月"}金额`}</p>
      <div class="chart" style="--baseline:${baseline}%"
          role="group" aria-label="${title}">
        ${series
          .map((point) => {
            const value = point[key];
            const magnitude = (Math.abs(value) / span) * 100;
            return `<button type="button" class="chart-column" data-chart-day="${point.key}" data-chart-key="${key}"
              aria-pressed="${point.key === selectedDay}" aria-label="${point.key} ${title} ${money(value)}">
            <span class="chart-bar ${value < 0 ? "negative" : ""}" aria-hidden="true"
                style="--bar-top:${value < 0 ? baseline : baseline - magnitude}%;--bar-size:${magnitude}%"></span>
          </button>`;
          })
          .join("")}
      </div>
      <div class="chart-axis" aria-hidden="true">
        ${series.length > 1 ? `<span>${formatDay(series[0].key)}</span>` : ""}
        <span>${formatDay(series.at(-1).key)}</span>
      </div>
      <details class="chart-table">
        <summary>${icon("流水")} 查看每${interval}明细</summary>
        <table><thead><tr><th scope="col">日期</th><th scope="col">${title}</th></tr></thead><tbody>
          ${series.map((point) => `<tr><td>${formatDay(point.key)}</td><td>${money(point[key])}</td></tr>`).join("")}
        </tbody></table>
      </details>
    </section>`;
}

function renderReport() {
  const { entries, series, ranking, monthly } = getReport();
  const t = totals(entries);
  const inventory = inventoryTotals();
  const maxUnits = Math.max(1, ...ranking.map((row) => Math.abs(row.units)));
  $("#report").innerHTML = `
    <div class="metric-grid">
      ${stat("净销售额", money(t.net))}
      ${stat("销售毛利", money(t.profit))}
      ${stat("净售出", t.units + " 件")}
      ${stat("退货金额", money(t.refunds))}
      ${stat("进货金额", money(t.purchases))}
      ${stat("当前库存成本", money(inventory.value))}
    </div>
    ${monthly ? '<p class="helper">汇总和排行统计全部流水，趋势图显示近 12 个月。</p>' : ""}
    <div class="chart-grid">
      ${chart(series, "net", monthly ? "每月净销售额" : "每日净销售额", monthly)}
      ${chart(series, "profit", monthly ? "每月销售毛利" : "每日销售毛利", monthly)}
    </div>
    <section class="card">
      <h3>${icon("库存")} 净销量排行</h3>
      ${
        ranking.length
          ? ranking
              .map(
                ({ name, units }) => `
        <div class="rank-row">
          <div class="row-heading"><strong>${esc(name)}</strong><span>${units} 件</span></div>
          <div class="rank-track" aria-hidden="true"><div class="${units < 0 ? "negative" : ""}"
            style="width:${(Math.abs(units) / maxUnits) * 100}%"></div></div>
        </div>`,
              )
              .join("")
          : '<p class="empty">这段时间还没有销售或退货。</p>'
      }
    </section>
    <p class="helper">毛利按移动加权平均成本计算，未扣房租、人工等费用。退货按实际退货日期冲减。</p>`;
}

function reportPage() {
  const periods = {
    today: "今天",
    week: "近 7 天",
    month: "本月",
    recent: "近 30 天",
    date: "指定日",
    all: "全部",
  };
  return `
    <h2>经营报表</h2>
    <div class="chips" aria-label="报表时段">
      ${Object.entries(periods)
        .map(([key, title]) =>
          button(
            "calendar",
            title,
            `data-period="${key}" aria-pressed="${key === reportPeriod}"`,
          ),
        )
        .join("")}
    </div>
    ${reportPeriod === "date" ? `<label>报表日期<input id="report-date" type="date" value="${esc(reportDate || dayKey(new Date()))}"></label>` : ""}
    <div id="report"></div>`;
}
