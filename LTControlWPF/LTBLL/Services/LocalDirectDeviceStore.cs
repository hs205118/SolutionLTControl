using LTBLL.Models;
using LTBLL.Utils;
using Newtonsoft.Json;
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;

namespace LTBLL.Services
{
  public class LocalDirectDeviceStore
  {
    private readonly string _filePath;
    private readonly object _lock = new();

    public LocalDirectDeviceStore()
    {
      var dir = Path.Combine(
          Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData),
          "LTControl");
      Directory.CreateDirectory(dir);
      _filePath = Path.Combine(dir, "local_direct_devices.json");
    }

    public List<LocalDirectDeviceConfig> LoadAll()
    {
      lock (_lock)
      {
        if (!File.Exists(_filePath))
        {
          return new List<LocalDirectDeviceConfig>();
        }

        try
        {
          var json = File.ReadAllText(_filePath);
          var data = JsonConvert.DeserializeObject<LocalDirectDeviceStoreFile>(json)
                     ?? new LocalDirectDeviceStoreFile();
          return data.Devices.OrderBy(d => d.CreatedAt).ToList();
        }
        catch (Exception ex)
        {
          LogWriter.W($"LocalDirectDeviceStore load failed: {ex.Message}; path={_filePath}");
          return new List<LocalDirectDeviceConfig>();
        }
      }
    }

    public void SaveAll(IEnumerable<LocalDirectDeviceConfig> devices)
    {
      lock (_lock)
      {
        var payload = new LocalDirectDeviceStoreFile
        {
          Devices = devices.OrderBy(d => d.CreatedAt).ToList()
        };
        var json = JsonConvert.SerializeObject(payload, Formatting.Indented);
        File.WriteAllText(_filePath, json);
      }
    }

    public string StorePath => _filePath;
  }
}
