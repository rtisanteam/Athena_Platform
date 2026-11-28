using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;

namespace Rtisan.Shared.DataImport;

/// <summary>The data import in a portal (28 Nov 2026: CFGC, then Athena-CE): a workbook's Upload item takes a system report
/// or client file through the column map, checks, load and processed data (CFG / ACE.Data_Upload, Data_Process), or keeps a
/// document (a policy) on the answer.
/// <code>builder.Services.AddRtisanDataImport(builder.Configuration);   p.UploadComponent = typeof(WorkbookUpload);
/// app.MapDataStoreExport();</code></summary>
public static class DataImportSetup
{
    public static IServiceCollection AddRtisanDataImport(this IServiceCollection services, IConfiguration configuration)
    {
        services.Configure<FileStorageOptions>(configuration.GetSection("Documents"));
        services.AddScoped<FileStorage>();      // uploads: SharePoint or this server, per App settings at each upload
        services.AddScoped<DataUploader>();     // a file into the Data Harvester (Data_Upload), then processed (Data_Process)
        return services;
    }
}