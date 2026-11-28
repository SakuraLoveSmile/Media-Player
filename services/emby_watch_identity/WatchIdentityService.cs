using System;
using MediaBrowser.Common.Plugins;
using MediaBrowser.Controller.Library;
using MediaBrowser.Controller.Net;
using MediaBrowser.Model.Services;

namespace MediaPlayer.WatchIdentity
{
    public sealed class Plugin : BasePlugin
    {
        public override Guid Id => new Guid("bb8a8c1f-df4c-4280-ae98-24799c692a1a");
        public override string Name => "MediaPlayer Watch Identity";
        public override string Description => "Identifies the signed-in Emby user for Watch Together.";
    }

    [Route("/MediaPlayer/WatchIdentity", "GET")]
    [Authenticated]
    public sealed class GetWatchIdentity : IReturn<WatchUser> { }

    public sealed class WatchUser
    {
        public string Id { get; set; }
        public string Name { get; set; }
        public WatchPolicy Policy { get; set; }
    }

    public sealed class WatchPolicy
    {
        public bool IsAdministrator { get; set; }
        public bool EnableMediaPlayback { get; set; }
    }

    public sealed class WatchIdentityService : IService, IRequiresRequest
    {
        private readonly IAuthorizationContext authorization;
        private readonly IUserManager users;

        public WatchIdentityService(IAuthorizationContext authorization, IUserManager users)
        {
            this.authorization = authorization;
            this.users = users;
        }

        public IRequest Request { get; set; }

        public object Get(GetWatchIdentity request)
        {
            Request.Response.AddHeader("Cache-Control", "private, no-store");
            var user = authorization.GetAuthorizationInfo(Request).User;
            if (user == null)
                throw new UnauthorizedAccessException("A signed-in Emby user is required.");

            var policy = users.GetUserPolicy(user);
            return new WatchUser
            {
                Id = user.Id.ToString("N"),
                Name = user.Name,
                Policy = new WatchPolicy
                {
                    IsAdministrator = policy.IsAdministrator,
                    EnableMediaPlayback = policy.EnableMediaPlayback
                }
            };
        }
    }
}
