package maint

import (
	"context"
	"fmt"
	"time"

	"github.com/scalesql/popmaint/internal/config"
	"github.com/scalesql/popmaint/internal/lockmon"
	"github.com/scalesql/popmaint/internal/mssqlz"
)

// DBMailHistory deletes old backup history records from the msdb database
func DBMailHistory(ctx context.Context, logger lockmon.ExecLogger, server mssqlz.Server, plan config.Plan, noexec bool) error {

	// build the command
	stmt := fmt.Sprintf(`
		SET XACT_ABORT ON;
		DECLARE @limit DATE = DATEADD(dd, -%d, GETDATE()); 
		EXEC msdb.dbo.sysmail_delete_log_sp @logged_before = @limit;
		EXEC msdb.dbo.sysmail_delete_mailitems_sp	@sent_before = @limit;`,
		plan.DBMailHistory.RetainDays)
	msg := fmt.Sprintf("%s: %s", server.ServerName, stmt)
	logger.Debug(msg, "server", server.ServerName)

	// run the command
	if !noexec {
		options := lockmon.Options{
			StatementTimeout: time.Duration(plan.DBMailHistory.StatementTimeout),
			BlockingTimeout:  time.Duration(plan.DBMailHistory.BlockingTimeout),
			BlockedTimeout:   time.Duration(plan.DBMailHistory.BlockedTimeout),
			IgnoreError976:   plan.IgnoreError976,
		}

		result := lockmon.ExecMonitor(ctx, logger, server.FQDN, stmt, options)
		if result.Sessions != nil {
			if len(result.Sessions) > 0 {
				for _, s := range result.Sessions {
					msg := fmt.Sprintf("id=%d blocker=%d %s", s.SessionID, s.BlockingID, mssqlz.TrimSQL(s.Statement, 60))
					logger.Error(msg,
						"stmt", mssqlz.TrimSQL(s.Statement, 200))
				}
			}
		}
		return result.Err
	}
	return nil
}
