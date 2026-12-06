import { Controller } from "@hotwired/stimulus"
import "highcharts"
import "highcharts/modules/accessibility"

// Renders a Highcharts chart from JSON the server computed (same data attributes as before).
// Styled mode: colours/fonts come from our stylesheet (--highcharts-color-N), so the strict CSP needs no inline styles.
// Datasets may carry `colorIndex` (whole series) or `colorIndexes` (one palette slot per point).
export default class extends Controller {
  static targets = ["canvas"]
  static values = { type: { type: String, default: "bar" }, labels: Array, datasets: Array, stacked: Boolean, horizontal: Boolean }

  connect() {
    const Highcharts = window.Highcharts
    if (!Highcharts) return
    this.chart = Highcharts.chart(this.canvasTarget, this.options())
  }

  disconnect() { this.chart?.destroy() }

  options() {
    const circular = ["doughnut", "pie"].includes(this.typeValue)
    return {
      chart: { styledMode: true, type: circular ? "pie" : this.chartType(), spacing: [8, 8, 24, 8], reflow: true },
      title: { text: undefined },
      credits: { enabled: true, text: "Highcharts.com", href: "https://www.highcharts.com" },
      legend: { enabled: circular || this.datasetsValue.length > 1, itemStyle: undefined },
      tooltip: { shared: !circular && this.datasetsValue.length > 1 },
      accessibility: { enabled: true, point: { valueDescriptionFormat: "{xDescription}{separator}{value}" } },
      lang: { thousandsSep: "," },
      ...(circular ? {} : { xAxis: { categories: this.labelsValue, crosshair: !this.horizontalValue }, yAxis: { min: 0, allowDecimals: false, title: { text: undefined } } }),
      plotOptions: {
        series: { stacking: this.stackedValue ? "normal" : undefined, animation: { duration: 400 } },
        pie: { innerSize: this.typeValue === "doughnut" ? "58%" : "0%", showInLegend: true, dataLabels: { enabled: true, format: "{point.percentage:.0f}%", distance: this.typeValue === "doughnut" ? -18 : 10, filter: { property: "percentage", operator: ">", value: 4 } } },
        column: { borderRadius: 4, groupPadding: 0.12 }, bar: { borderRadius: 4, groupPadding: 0.12 }
      },
      series: circular ? this.pieSeries() : this.cartesianSeries()
    }
  }

  chartType() {
    if (this.typeValue === "line") return "line"
    return this.horizontalValue ? "bar" : "column"
  }

  pieSeries() {
    const set = this.datasetsValue[0] || { data: [], label: "" }
    return [{ type: "pie", name: set.label, data: this.labelsValue.map((name, i) => ({ name, y: set.data[i] || 0, colorIndex: set.colorIndexes?.[i] ?? i % 10 })) }]
  }

  cartesianSeries() {
    return this.datasetsValue.map((set, i) => ({
      name: set.label,
      colorIndex: set.colorIndex ?? i % 10,
      data: set.colorIndexes ? set.data.map((y, j) => ({ y, colorIndex: set.colorIndexes[j] })) : set.data
    }))
  }
}
