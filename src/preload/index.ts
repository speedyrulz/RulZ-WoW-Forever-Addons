import { contextBridge, ipcRenderer } from 'electron'
import type { InstallerApi } from '@shared/types'

const api: InstallerApi = {
  wowState: () => ipcRenderer.invoke('wow:state'),
  scan: () => ipcRenderer.invoke('wow:scan'),
  chooseFolder: () => ipcRenderer.invoke('wow:choose'),
  selectFolder: (dir) => ipcRenderer.invoke('wow:select', dir),
  openAddonsFolder: () => ipcRenderer.invoke('wow:openAddons'),
  openSettingsFolder: () => ipcRenderer.invoke('wow:openSettings'),
  launchGame: () => ipcRenderer.invoke('wow:launch'),
  listAddons: () => ipcRenderer.invoke('addons:list'),
  checkForUpdates: () => ipcRenderer.invoke('updates:check'),
  install: (id) => ipcRenderer.invoke('addons:install', id),
  uninstall: (id) => ipcRenderer.invoke('addons:uninstall', id),
  updateAll: () => ipcRenderer.invoke('addons:updateAll')
}

contextBridge.exposeInMainWorld('installer', api)
