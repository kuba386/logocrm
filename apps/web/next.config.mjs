/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  // Пакеты воркспейса поставляются как TypeScript-исходники
  transpilePackages: ['@logocrm/core', '@logocrm/contracts', '@logocrm/db'],
  experimental: {
    // Клиентский кэш переходов: открытый за последние 30 с экран показывается
    // мгновенно, без запроса к серверу. Свежесть держат действия: каждое
    // изменяющее действие зовёт revalidatePath, а он сбрасывает весь кэш
    // (вход, выход, смена центра — revalidatePath('/', 'layout')). Изменения
    // других пользователей и бота видны не позже чем через 30 с.
    staleTimes: { dynamic: 30 },
  },
}

export default nextConfig
