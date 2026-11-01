using Dapper;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.Options;
using AthenaCE.Portal.Data;

namespace AthenaCE.Portal.Services;

public sealed class WorkerOptions
{
    public bool Enabled { get; set; } = true;
    public int IntervalSeconds { get; set; } = 60;
}

/// <summary>Runs the task queue (schedules, then queued tasks) for ACE and every premium schema: EXEC ACE.TaskQ_RunAll.
/// Uses the Worker connection (Application Name=AthenaCE Worker): the database refuses the worker from the portal.</summary>
public sealed class TaskQueueWorker(AceConnections connections, IOptions<WorkerOptions> options, ILogger<TaskQueueWorker> log) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!options.Value.Enabled)
        {
            log.LogInformation("Task queue worker is switched off (Worker:Enabled = false).");
            return;
        }

        var interval = TimeSpan.FromSeconds(Math.Max(15, options.Value.IntervalSeconds));
        using var timer = new PeriodicTimer(interval);
        do
        {
            try
            {
                await using var c = new SqlConnection(connections.Worker);
                await c.OpenAsync(stoppingToken);
                await c.ExecuteAsync(new CommandDefinition($"[{connections.DirectorySchema}].TaskQ_RunAll",
                    new { inMaxSeconds = Math.Max(10, (int)interval.TotalSeconds - 10) },
                    commandType: System.Data.CommandType.StoredProcedure, commandTimeout: (int)interval.TotalSeconds + 30,
                    cancellationToken: stoppingToken));
            }
            catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested) { }
            catch (Exception e)
            {
                log.LogError(e, "Task queue run failed.");
            }
        }
        while (await timer.WaitForNextTickAsync(stoppingToken));
    }
}
