'use client'

import Papa from 'papaparse'
import { unzipSync, strFromU8 } from 'fflate'
import type { ImportCell } from '@logocrm/core'

/**
 * Файл импорта → таблица ячеек (первая строка — заголовки). Только чтение в
 * браузере: права и решения — в SQL (import_students, 0118).
 *
 * CSV — PapaParse (MIT) без download/worker: в сеть не ходит. XLSX — fflate
 * (MIT) распаковывает архив, первый лист читает DOMParser: числа остаются
 * числами (серийная дата Excel разбирается в core), строки — из sharedStrings.
 */
export async function readImportTable(file: File): Promise<ImportCell[][]> {
  const name = file.name.toLowerCase()
  if (name.endsWith('.xlsx')) return readXlsx(new Uint8Array(await file.arrayBuffer()))
  if (name.endsWith('.csv') || name.endsWith('.txt')) return readCsv(await file.text())
  throw new Error('Загрузите файл .xlsx или .csv. Старый формат .xls сохраните в Excel как .xlsx')
}

function readCsv(text: string): ImportCell[][] {
  // Разделитель угадывает PapaParse: Excel в русской локали сохраняет «;».
  const result = Papa.parse<string[]>(text.replace(/^﻿/, ''), { skipEmptyLines: 'greedy' })
  return result.data
}

const NS = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main'

function colIndex(ref: string): number {
  let n = 0
  for (const ch of ref.replace(/[0-9]/g, '')) n = n * 26 + (ch.charCodeAt(0) - 64)
  return n - 1
}

function readXlsx(bytes: Uint8Array): ImportCell[][] {
  let files: Record<string, Uint8Array>
  try {
    files = unzipSync(bytes, {
      filter: (f) => f.name === 'xl/sharedStrings.xml' || f.name === 'xl/worksheets/sheet1.xml',
    })
  } catch {
    throw new Error('Файл не читается как .xlsx — сохраните его в Excel заново')
  }
  const sheetBytes = files['xl/worksheets/sheet1.xml']
  if (!sheetBytes) throw new Error('В файле не найден первый лист')

  const parser = new DOMParser()
  const shared: string[] = []
  const sharedBytes = files['xl/sharedStrings.xml']
  if (sharedBytes) {
    const doc = parser.parseFromString(strFromU8(sharedBytes), 'application/xml')
    for (const si of Array.from(doc.getElementsByTagNameNS(NS, 'si'))) {
      shared.push(Array.from(si.getElementsByTagNameNS(NS, 't')).map((t) => t.textContent ?? '').join(''))
    }
  }

  const sheet = parser.parseFromString(strFromU8(sheetBytes), 'application/xml')
  const table: ImportCell[][] = []
  for (const row of Array.from(sheet.getElementsByTagNameNS(NS, 'row'))) {
    const cells: ImportCell[] = []
    for (const c of Array.from(row.getElementsByTagNameNS(NS, 'c'))) {
      const ref = c.getAttribute('r')
      const index = ref ? colIndex(ref) : cells.length
      const type = c.getAttribute('t')
      const v = c.getElementsByTagNameNS(NS, 'v')[0]?.textContent ?? null
      let value: ImportCell = null
      if (type === 's' && v !== null) value = shared[Number(v)] ?? ''
      else if (type === 'inlineStr') value = Array.from(c.getElementsByTagNameNS(NS, 't')).map((t) => t.textContent ?? '').join('')
      else if (type === 'str' || type === 'b' || type === 'e') value = v
      else if (v !== null) value = Number.isFinite(Number(v)) ? Number(v) : v
      cells[index] = value
    }
    table.push(Array.from(cells, (x) => x ?? null))
  }
  return table
}
